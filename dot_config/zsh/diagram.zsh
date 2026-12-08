# Export Mermaid diagrams to files and let the desktop choose the viewer.
_DIAGRAM_MMDC_WIDTH=1600
_DIAGRAM_MMDC_SCALE=2
: "${_DIAGRAM_MMDC_BG:=white}"
: "${_DIAGRAM_MMDC_THEME:=}"

_diagram_render() {
  local input="$1" output="$2"
  local -a theme_args=()
  command -v mmdc >/dev/null 2>&1 || {
    error_log "diagram" "mmdc not found in PATH"
    return 1
  }
  [[ -n "${_DIAGRAM_MMDC_THEME:-}" ]] && theme_args=(-t "$_DIAGRAM_MMDC_THEME")
  mmdc -i "$input" -o "$output" --backgroundColor "$_DIAGRAM_MMDC_BG" \
    -w "$_DIAGRAM_MMDC_WIDTH" -s "$_DIAGRAM_MMDC_SCALE" "${theme_args[@]}"
}

diagram() {
  local subcmd="${1:-help}"
  shift 2>/dev/null

  case "$subcmd" in
    render|svg)
      local input="${1:-}" extension=png output
      [[ "$subcmd" == svg ]] && extension=svg
      [[ -n "$input" ]] || {
        error_log "diagram" "Usage: diagram $subcmd <file.mmd> [output.$extension]"
        return 1
      }
      output="${2:-${input:r}.$extension}"
      info_log "diagram" "Rendering $input → $output"
      _diagram_render "$input" "$output"
      ;;

    open|view)
      local input="${1:-}" opener
      [[ -n "$input" ]] || {
        error_log "diagram" "Usage: diagram $subcmd <file>"
        return 1
      }
      # Both desktops use their normal file association, including for Excalidraw files.
      if command -v open >/dev/null 2>&1; then
        opener=open
      elif command -v xdg-open >/dev/null 2>&1; then
        opener=xdg-open
      else
        error_log "diagram" "No desktop file opener found (install open or xdg-open)"
        return 1
      fi
      command "$opener" "$input"
      ;;

    help|*)
      print -r -- "Usage: diagram <render|svg|open> [file] [output]"
      ;;
  esac
}
