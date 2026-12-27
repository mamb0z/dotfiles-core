# Portable dotfiles core

Chezmoi-managed terminal and editor configuration shared across machines. The
deployed `dotfiles` command is the controller for this core and the active
machine overlay. The minimal Linux profile targets Arch Linux and installs
official repository packages with pacman. Machine-specific applications,
identities, secrets and hotkeys are intentionally outside this repository.

```sh
./dot_local/bin/executable_dotfiles doctor --profile core
./dot_local/bin/executable_dotfiles plan --profile core
./dot_local/bin/executable_dotfiles apply --profile core
```

`bootstrap.sh` remains a compatibility delegate to the same controller. Its
`--dry-run` flag routes to `dotfiles plan`; planning, doctor, and verification
never install packages, clone repositories, change the login shell, enable
services, or write managed targets.

On Arch, apply first checks for missing bootstrap packages. When it finds any,
it refreshes pacman databases, performs a full system upgrade, and installs
them in one transaction. If everything is installed, it does not run pacman.

<!-- The controller leaves this account setting manual so apply needs no privileged shell change. -->

On Linux, choose zsh as your login shell once with `chsh -s "$(command -v zsh)"`.
The controller installs the package but leaves this account setting to you.

Apply then fetches the Yazi plugin pinned in
`dot_config/yazi/package.toml`. `init.lua` loads the `git` plugin, so Yazi fails
at launch without it. Like the package step, it does nothing when every pinned
package is already deployed.

<!-- `ya pkg upgrade` owns the manifest output, so its explanations live here. -->

The manifest pins Git status, pane borders, a Starship path header, and labeled
file jumping. `dotfiles upgrade` lets `ya pkg upgrade` rewrite this generated
manifest in scratch space, then copies back its complete successful result.

## Halloy

<!-- Documents the IRC setup so the NickServ login needs no rediscovery on a new machine. -->

`.chezmoitemplates/halloy/config.toml` is the single source, rendered by two
thin targets because Halloy reads
`~/Library/Application Support/halloy/config.toml` on macOS and
`~/.config/halloy/config.toml` elsewhere, and `.chezmoiignore` deploys only the
one this OS reads.

It joins two networks as `mamb0z`: OFTC for the Asahi and kernel development
channels (`#kernelnewbies`, `#dri-devel`, `#linux-rt`, ...), and Libera.Chat for
`##kernel` and `#osdev`.

Libera logs in to NickServ over SASL. The password never enters this repo;
`password_command` reads it from the OS secret store at connect time, so store
it once per machine before starting Halloy:

```sh
# macOS (Keychain)
security add-generic-password -a mamb0z -s irc-libera -w
# Linux (libsecret)
secret-tool store --label="Libera IRC" service irc-libera
```

On macOS, answer "Always Allow" when Keychain first asks whether Halloy can read
the item. `/whois mamb0z` on Libera should then report the nick as logged in.
The account itself is registered once with
`/msg NickServ REGISTER <password> <email>` and confirmed from the emailed
`VERIFY` command. OFTC has no automatic login configured.

## Local AI gateway

<!-- Minuet uses the same gateway container setup creates, without a separate availability probe. -->

`~/.config/ai-gateway/setup.zsh` runs [Bifrost](https://github.com/maximhq/bifrost)
in Docker on `127.0.0.1:4000` (dashboard at the same address), and Minuet points
directly to that container. It is opt-in per machine: the upstream Ollama
URL names a private host, so it lives in the OS secret store, not this repo.
Store it once, then run setup (every later apply reruns it, retrying if Docker
was down and leaving an unchanged gateway running):

```sh
# macOS (Keychain)
security add-generic-password -a "$USER" -s ai-gateway-upstream -w
# Linux (libsecret)
secret-tool store --label="AI gateway upstream" service ai-gateway-upstream

~/.config/ai-gateway/setup.zsh
```

Setup generates `~/.config/ai-gateway/secrets.env` (mode 600) with the client
key (`AI_GATEWAY_KEY`, sent as `Authorization: Bearer`) and the dashboard
password (user `admin`, `BIFROST_ADMIN_PASSWORD`). Docker must be running.

## If the shell looks unconfigured

No atuin on `^R`, no zoxide, a plain prompt: the account is still on its old
login shell, so `~/.zshrc` was never read and nothing here loaded. Check with

```sh
getent passwd "$USER" | cut -d: -f7
```

and fix it by running `chsh -s "$(command -v zsh)"`. The controller no longer
changes the account shell. The choice applies to new sessions only — log out
and back in, or open a new terminal.

Two things `dot_config/zsh/plugins.zsh` reaches for have no official repository
build at all — `carapace-bin` and `fzf-tab` — so they are listed apart from the
pacman manifest, in `.chezmoitemplates/packages/aur/common.tmpl`, and installed
with yay or paru. A core-only apply warns and skips when no helper exists. Once
a helper is available, a requested build/install failure fails the apply instead
of leaving completion silently degraded. The `riced-linux` controller profile
requires an existing yay or paru helper when AUR packages are enabled.

Apply also installs the runtimes pinned in `dot_config/mise/config.toml`.
Activating mise only puts installed tools on PATH, so without this step a
machine has mise and no node, which is enough to break mason's LSP installs. It
gates on `mise ls --missing` and does nothing when every runtime is present.

Run `dotfiles verify` before every commit. It renders active sources, checks
cross-source ownership and removal collisions, validates repository config,
scans Git history for secrets, and invokes `scripts/check-public.sh` for the
public boundary. Install pre-commit hooks with `pre-commit install` in each
checkout that has a `.pre-commit-config.yaml`.

## Controller

After the first apply, `~/.local/bin/dotfiles` supports:

- `doctor` for read-only prerequisite, version, output, and asset checks;
- `pull` to fast-forward the portable core and active overlay repositories;
- `plan` for the ordered, non-mutating core/overlay destination diff;
- `apply --skip packages,tools,services` for a controlled layered apply;
- `upgrade` to upgrade brew or pacman/AUR packages and move core's pins
  forward (mise runtimes, the Neovim lockfile, Yazi packages) in this checkout,
  then apply them; `--dry-run` lists what is outdated, `--skip` takes the apply
  groups plus `nvim`, and mise keeps prefix-pinned runtimes inside their
  configured compatibility range;
- `verify` for repository maintenance;
- `exec --secrets ai|aws -- command ...` to expose credentials only to one
  child process.

Onboarding starts by cloning this public core. The controller then clones and
applies exactly one private overlay:

```sh
git clone https://github.com/mamb0z/dotfiles-core.git ~/.local/share/chezmoi-core
~/.local/share/chezmoi-core/dot_local/bin/executable_dotfiles init personal-mac
# or, on Arch/Niri:
~/.local/share/chezmoi-core/dot_local/bin/executable_dotfiles init riced-linux
```

## Kitty

`dot_config/kitty/kitty.conf.tmpl` carries the portable terminal layer: settings,
the full keybinding set, `themes.conf` and the `kitten ssh` configuration. Chords
use `ctrl` as their shared modifier, so one layout serves macOS and Linux; the
macOS-only settings are gated on `.chezmoi.os`. Kitty therefore owns matching
terminal control chords before the shell or an application can receive them.

`globinclude local.d/*.conf` lets a private overlay or a single machine override
the preceding bindings. The workspace picker forwards its shortcuts after the
include, and those bindings apply only while its overlay has focus.

## Themes

Gogh is the only palette source. `theme` downloads its validated JSON
catalog, imports the selected palette into XDG data, and applies generated
colors to Kitty, Zsh, tmux, Neovim, Yazi, fzf, bat/delta, and eza. See
`docs/THEMES.md` for commands, storage paths, and fresh-install behavior.
