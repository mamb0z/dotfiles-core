# Theme system

Gogh's validated JSON catalog is the single source of terminal palettes. The
repository contains adapters, not hand-maintained palette files.

```sh
theme          # browse, import, and apply any Gogh palette
theme refresh  # refresh the Gogh catalog before browsing
theme status   # show the current palette and mode
theme reset    # return to the system default and notify running apps
theme nord     # import by slug and apply (also accepts gogh-nord or "Ayu Light")
theme favorite # save the active theme for offline use
theme favorites  # choose a saved theme with fzf
theme unfavorite # remove the active theme from favorites
theme previous   # toggle between the last two distinct palettes
```

The catalog is cached at `~/.cache/dotfiles/gogh/themes.json`. Each selection
is compiled to `~/.local/share/dotfiles/gogh/themes/gogh-<slug>.sh`; these files
are runtime data and are not managed by chezmoi. The generated file carries the
exact Gogh ANSI palette. The shared compiler in `ui-colors.py` derives readable
text, surfaces, syntax colors, selections and badge labels once per palette.
Starship uses a cached copy of the managed layout with a generated color table,
so the prompt can adjust contrast without changing terminal ANSI colors.

- Kitty and Yazi receive literal generated color configuration.
- Neovim and lualine use the repository's `dotfiles-gogh` renderers.
- bat and delta use bat's ANSI theme.
- eza uses its generic ANSI theme.
- Zsh, tmux, and fzf use semantic colors derived from Gogh's ANSI slots.

The system defaults are Gogh's Kanagawa Dragon and Kanagawa Lotus. If a
default or persisted generated file is missing, the shell re-imports it by
slug from the cached catalog, fetching the catalog when necessary. A fresh
machine therefore needs `curl`, `jq`, and network access for its first theme;
after import, normal startup and switching among imported themes are offline.

The preference lives in `~/.local/state/dotfiles/theme` and is absent in system
mode. Its sibling `theme-active` stores the resolved name, previous name, mode
and compiled color assignments. Neovim reads that snapshot even when launched
outside a terminal. Other Zsh sessions notice changed colors at their next
prompt. Favorites live in `theme-favorites`. These paths respect `XDG_STATE_HOME`.

<!-- Preserve the migration details for machines that still have the old theme files. -->

Selections left by
the former curated-file system are migrated automatically to their `gogh-`
names when the same slug exists in Gogh. Generated files from the former system
are also detected by format version and recompiled without curated mappings.
