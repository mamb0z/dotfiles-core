# Run with zsh -f. Keep generated files and live notifications away from the desktop.
set -e
root=${0:A:h:h:h}
mini="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy/mini.base16"
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
export HOME="$sandbox" XDG_STATE_HOME="$sandbox/state" XDG_DATA_HOME="$sandbox/data" XDG_CACHE_HOME="$sandbox/cache" XDG_CONFIG_HOME="$sandbox/.config"
export TMUX_TMPDIR="$sandbox" TERM=xterm-256color
unset TMUX STARSHIP_CONFIG
_theme_dir="$HOME/.config/zsh/theme"
mkdir -p "$_theme_dir/apps" "$XDG_CACHE_HOME/dotfiles/gogh"
cp "$root/dot_config/starship.toml" "$HOME/.config/"
for src in "$root"/dot_config/zsh/theme/{*.tmpl,*.py,apps/*.zsh*}; do
  rel=${src#*/dot_config/zsh/theme/}
  sed "s|{{ .chezmoi.homeDir }}|$HOME|g" "$src" > "$_theme_dir/${rel%.tmpl}"
done
# Exercise real color rendering with a small, deterministic offline catalog.
jq -n '[["Kanagawa Dragon","dark","#111111"],["Ayu Light","light","#fafafa"],["Nord","dark","#222222"]][] |
  {name:.[0], variant:.[1], background:.[2],foreground:"#999999"} |
  . + (reduce range(1;17) as $i ({}; .["color_" + (("0"+($i|tostring))[-2:])]="#888888"))' |
  jq -s . > "$XDG_CACHE_HOME/dotfiles/gogh/themes.json"
info_log() { print -r -- "$@" }
warn_log() { print -ru2 -- "$@" }
error_log() { print -ru2 -- "$@" }
pkill() { return 0 }
ya() { return 0 }
# Forward only to the test editor, never to sockets discovered on the desktop.
export XDG_RUNTIME_DIR="$sandbox"
editor="$sandbox/nvim.$$.0"
nvim() {
  [[ "$3" == "$editor" ]] || return 0
  command nvim "$@"
}
curl() { return 1 }
fzf() { head -1 }
source "$_theme_dir/config.zsh"
source "$_theme_dir/core.zsh"
source "$_theme_dir/command.zsh"
_detect_system_theme() { print dark }
# A named server outside the caller's session should receive command switches.
if (( $+commands[tmux] )); then
  tmux -L theme-test -f /dev/null new-session -d 'sleep 30'
  trap 'tmux -L theme-test kill-server 2>/dev/null || true; rm -rf -- "$sandbox"' EXIT
fi
source "$_theme_dir/init.zsh"
[[ "$_DOTFILES_THEME_NAME" == gogh-kanagawa-dragon ]] || exit 1
theme ayu-light
theme favorite
theme favorite
[[ "$(< "$_DOTFILES_THEME_FAVORITES")" == gogh-ayu-light ]] || exit 1
theme gogh-nord
theme previous
[[ "$_DOTFILES_THEME_NAME" == gogh-ayu-light ]] || exit 1
theme previous
[[ "$_DOTFILES_THEME_NAME" == gogh-nord ]] || exit 1
theme favorites
[[ "$_DOTFILES_THEME_NAME" == gogh-ayu-light ]] || exit 1
theme unfavorite
[[ -z "$(< "$_DOTFILES_THEME_FAVORITES")" ]] || exit 1
grep -F "fg=$theme_ui_fg,bg=$theme_ui_surface" "$HOME/.config/tmux/themes/current.conf"
grep -F "$theme_ui_prompt_blue" "$STARSHIP_CONFIG"
[[ "$_prompt_dir_color" == "$theme_ui_prompt_blue" ]] || exit 1
if (( $+commands[tmux] )); then
  [[ "$(tmux -L theme-test show-options -gv status-style)" == "fg=$theme_ui_fg,bg=$theme_ui_surface" ]] || exit 1
fi
# Regenerate a missing output even when the palette and the stamp match.
rm "$HOME/.config/bat/config"
_init_theme
[[ -s "$HOME/.config/bat/config" ]] || exit 1
# A reimport with a different background must refresh another shell under the same name.
(
  sed 's/^bg=.*/bg="#eeeeee"/' "$_DOTFILES_GOGH_THEMES_DIR/gogh-ayu-light.sh" > "$sandbox/changed"
  mv "$sandbox/changed" "$_DOTFILES_GOGH_THEMES_DIR/gogh-ayu-light.sh"
  theme "Ayu Light"
)
_theme_sync_shell
[[ "$bg" == "#eeeeee" && "$_DIAGRAM_MMDC_BG" == "$bg" ]] || exit 1
# Check an actual live editor when the installed colorscheme dependency is available.
if (( $+commands[nvim] )) && [[ -d "$mini" ]]; then
  command nvim --headless -u NONE -i NONE --listen "$editor" --cmd "set rtp^=$root/dot_config/nvim" \
    --cmd "set rtp^=$mini" -c "lua require('dotfiles.theme').prepare()" &
  editor_pid=$!
  for attempt in {1..100}; do [[ -S "$editor" ]] && break; sleep .02; done
  [[ -S "$editor" ]] || exit 1
  sleep .1
fi
# Reset in a separate shell so the original prompt must notice the change.
( theme reset )
_theme_sync_shell
[[ "$_DOTFILES_THEME_NAME" == gogh-kanagawa-dragon && ! -f "$_DOTFILES_THEME_FILE" ]] || exit 1
if [[ -n "$editor_pid" ]]; then
  result=$(command nvim --server "$editor" --remote-expr '$_DOTFILES_THEME_NAME' 2>&1)
  command nvim --server "$editor" --remote-send '<Cmd>qa!<CR>'
  wait "$editor_pid"
  [[ "$result" == gogh-kanagawa-dragon ]] || { echo "Unexpected live theme $result"; exit 1; }
fi
if (( $+commands[nvim] )); then
  # Fail explicitly on a Lua exception because :qa alone can hide it.
  command nvim --headless -u NONE -i NONE --cmd "set rtp^=$root/dot_config/nvim" \
    -c "lua local t=require('dotfiles.theme').prepare(); assert(t.name == 'gogh-kanagawa-dragon' and t.surface == '$theme_ui_surface')" \
    -c 'if !empty(v:errmsg) | cquit | endif' -c qa
fi
# A missing system palette must not destroy a working choice.
theme nord
_DOTFILES_DARK_THEME=gogh-missing
if theme reset; then exit 1; fi
[[ "$(< "$_DOTFILES_THEME_FILE")" == gogh-nord ]] || exit 1
print 'Theme checks passed'
