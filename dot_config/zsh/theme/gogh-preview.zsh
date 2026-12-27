#!/usr/bin/env zsh

# preview catalog colors in-process so choosing a Gogh theme does not mutate config.
emulate -L zsh

catalog_file="$1"
index="$2"

[[ -f "$catalog_file" && "$index" == <-> ]] || exit 1
command -v jq &>/dev/null || exit 1

record=$(jq -er --argjson index "$index" '
  .[$index]
  | select(.variant == "dark" or .variant == "light")
  | [.name, .variant, .background, .foreground,
    .color_01, .color_02, .color_03, .color_04,
    .color_05, .color_06, .color_07, .color_08,
    .color_09, .color_10, .color_11, .color_12,
    .color_13, .color_14, .color_15, .color_16][]
' "$catalog_file") || exit 1

values=("${(@f)record}")
[[ ${#values} -eq 20 ]] || exit 1

for color in "${values[@]:2}"; do [[ "$color" =~ '^#[0-9A-Fa-f]{6}$' ]] || exit 1; done

# 38 selects the foreground and 48 the background.
truecolor() {
  local color="${2#\#}"
  printf '\e[%d;2;%d;%d;%dm' "$1" "$((16#${color[1,2]}))" "$((16#${color[3,4]}))" "$((16#${color[5,6]}))"
}

paint() { truecolor 38 "$1"; print -rn -- "$2"; }

printf '\e[1m%s\e[0m  %s\n' "$values[1]" "$values[2]"
printf 'Gogh catalog · exact terminal palette\n\n'

truecolor 48 "$values[3]"
paint "$values[4]" '  background / foreground  '
printf '\e[0m  %s  %s\n\n' "$values[3]" "$values[4]"

for label offset in normal 4 bright 12; do
  printf '%s  ' "$label"
  for color in "${values[@]:$offset:8}"; do
    truecolor 48 "$color"
    printf '    \e[0m '
  done
  printf '\n        blk  red  grn  ylw  blu  mag  cyn  wht\n\n'
done

paint "$values[7]" '~/code/project '
paint "$values[8]" 'main '
paint "$values[6]" '+2 '
paint "$values[5]" $'!1\n'
paint "$values[9]" '❯ '
paint "$values[4]" $'git status\n\e[0m'
