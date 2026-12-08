#!/usr/bin/env zsh
# Keep shell logs visible in the terminal so users do not need a separate log file.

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

log_command() {
  local component="$1" description="$2"
  shift 2
  debug_log "$component" "Running: $description"
  "$@"
  local exit_code=$?
  if (( exit_code == 0 )); then
    debug_log "$component" "Completed: $description"
  else
    error_log "$component" "Failed: $description (exit $exit_code)"
  fi
  return "$exit_code"
}
