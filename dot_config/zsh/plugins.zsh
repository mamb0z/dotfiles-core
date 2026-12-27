# initialize optional shell enhancements only when their binaries are available.
# Plugin initialization

# Make `cd` zoxide-aware; its chpwd hook records each directory exactly once.
# Cached (see _dotfiles_cached_init in ~/.zshrc) so no shell forks zoxide.
_dotfiles_cached_init zoxide zoxide init zsh --cmd cd && alias zi=cdi
# Initialize atuin
_dotfiles_cached_init atuin atuin init zsh --disable-up-arrow

# Carapace configuration
export CARAPACE_BRIDGES='zsh,fish,bash,inshellisense'
# The generated script calls carapace at completion time, so caching the
# setup itself is safe; CARAPACE_BRIDGES above is read then, not baked in.
_dotfiles_cached_init carapace carapace _carapace zsh

# Standard Zsh matching rules - helps with prefix handling and fuzzy matching
# This allows fzf-tab to correctly identify path prefixes (like 'dir/') vs search queries
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*' 'l:|=* r:|=*'

# Source a packaged zsh plugin from Homebrew or Arch's shared-data directory.
_source_zsh_plugin() {
  local name=$1 file=$2 root
  local -a roots

  [[ -n $HOMEBREW_PREFIX ]] && roots+=("$HOMEBREW_PREFIX/share")
  # A sentinel rather than "$(brew --prefix)/share". Building the array eagerly
  # forked brew on every call -- ~11ms, three calls per shell -- even though
  # $HOMEBREW_PREFIX above answers the same question and always matches first
  # on a machine where `brew shellenv` ran. Resolved only if the loop actually
  # reaches it, and then cached for the other two calls.
  (( $+commands[brew] )) && roots+=('@brew')
  roots+=(/usr/share/zsh/plugins)

  for root in "${roots[@]}"; do
    if [[ $root == '@brew' ]]; then
      [[ -n ${_ZSH_PLUGIN_BREW_SHARE+x} ]] || typeset -g _ZSH_PLUGIN_BREW_SHARE="$(brew --prefix)/share"
      root=$_ZSH_PLUGIN_BREW_SHARE
    fi
    if [[ -f "$root/$name/$file" ]]; then source "$root/$name/$file"; return; fi
  done
}

# fzf-tab configuration
_source_zsh_plugin fzf-tab fzf-tab.zsh

# Configure fzf-tab query-string to use only 'prefix' (fixes carapace subdirectory issue)
# Default is 'prefix input first', but 'input' causes 'folder/' to be used as search query
# With carapace, using only 'prefix' prevents the typed path from filtering results
zstyle ':fzf-tab:*' query-string prefix

# disable sort when completing `git checkout`
zstyle ':completion:*:git-checkout:*' sort false
# set descriptions format to enable group support
zstyle ':completion:*:descriptions' format '[%d]'
# set list-colors to enable filename colorizing
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
# force zsh not to show completion menu, which allows fzf-tab to capture the unambiguous prefix
zstyle ':completion:*' menu no
# Smart preview: only show for file/directory groups
zstyle ':fzf-tab:complete:*:*' fzf-preview '[[ "$group" == *"files"* || "$group" == *"directories"* || "$group" == *"directory"* ]] && {
  local target=${realpath:-$word}
  target="${target% }"

  if [[ -d "$target" ]]; then
    eza -1 --icons --color=always "$target" 2>/dev/null
  elif [[ -f "$target" ]]; then
    if file --mime "$target" 2>/dev/null | grep -q "charset=binary"; then
      echo "📦 Binary file: $(file -b "$target")"
    else
      bat --paging=never --color=always --style=numbers "$target" 2>/dev/null
    fi
  fi
} || :'

# Hide preview window border when no content (threshold < 1 line)
# Set overall completion window size to 60% of screen height
zstyle ':fzf-tab:complete:*:*' fzf-flags --height=60% --preview-window=down:30%:wrap:border-top:~0

# switch group using < and >
zstyle ':fzf-tab:*' switch-group '<' '>'

# Ctrl+U / Ctrl+D scroll the candidate list half a page, matching vi and the
# same pair in `tmux/relative-copy-mode.py`. fzf-tab *appends* `fzf-bindings`
# to its own defaults (tab:down, btab:up, change:top, ctrl-space:toggle,
# bspace/ctrl-h:backward-delete-char) instead of replacing them, so those and
# the switch-group keys are untouched. This does override two fzf defaults:
# ctrl-u was unix-line-discard (clearing the query), and ctrl-d was
# delete-char/eof, which closes fzf outright when the query is empty.
# Not the arrow keys: macOS claims Ctrl+Up/Ctrl+Down for Mission Control and
# Application Windows (symbolic hotkeys 32/33), so those never reach kitty.
zstyle ':fzf-tab:*' fzf-bindings 'ctrl-u:half-page-up' 'ctrl-d:half-page-down'

# zsh-autosuggestions configuration
_source_zsh_plugin zsh-autosuggestions zsh-autosuggestions.zsh

# zsh-syntax-highlighting configuration (must be last)
_source_zsh_plugin zsh-syntax-highlighting zsh-syntax-highlighting.zsh
