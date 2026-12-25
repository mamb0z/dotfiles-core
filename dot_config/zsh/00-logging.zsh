#!/usr/bin/env zsh
# Keep shell logs visible in the terminal so users do not need a separate log file.
# Only the four levels are here; the log_command wrapper went because nothing called it.

debug_log() {
  if (( ${DEBUG_DOTFILES:-0} >= 1 )); then
    printf 'debug:   [%s] %s\n' "$1" "${*:2}"
  fi
  return 0
}

info_log() {
  printf 'info:    [%s] %s\n' "$1" "${*:2}"
}

warn_log() {
  printf 'warning: [%s] %s\n' "$1" "${*:2}" >&2
}

error_log() {
  printf 'error:   [%s] %s\n' "$1" "${*:2}" >&2
}
