#!/usr/bin/env bash
# Prints the zenity --text label for the sudo password dialog.
#
# Reads the NUL-separated command line of the sudo process on stdin and takes
# sudo's own prompt as $1. The command is shell-quoted and wrapped at spaces to
# WIDTH columns; backslashes are doubled because zenity unescapes the label.

width="${WIDTH:-100}"

quote() {
  if [[ "$1" =~ ^[A-Za-z0-9_./=:,@%+#-]+$ ]]; then
    printf '%s' "$1"
  else
    printf "'%s'" "${1//\'/\'\\\'\'}"
  fi
}

words=()
while IFS= read -r -d '' arg; do words+=("$(quote "$arg")"); done

if [ "${#words[@]}" -eq 0 ]; then
  label="${1:-Authentication is required.}"
else
  command="" line=""
  for word in ${words[*]}; do
    if [ -n "$line" ] && [ $((${#line} + 1 + ${#word})) -gt "$width" ]; then
      command+="$line"$'\n'
      line="$word"
    else
      line="${line:+$line }$word"
    fi
  done
  command+="$line"
  label=$(printf 'Run as root:\n\n%s\n\n%s' "$command" "${1:-Password:}")
fi
printf '%s' "${label//\\/\\\\}"
