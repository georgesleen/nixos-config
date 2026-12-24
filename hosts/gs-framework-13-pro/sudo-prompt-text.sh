#!/usr/bin/env bash
# Prints the text that shows a sudo command to the user before they approve it.
#
# Usage: sudo-prompt-text.sh dialog [prompt] | notification <tty>
#
# Reads the NUL-separated command line of the sudo process on stdin. The
# command is shell-quoted and wrapped at spaces to WIDTH columns. `dialog`
# prints a zenity --text label that ends with sudo's own prompt; backslashes
# are doubled because zenity unescapes the label. `notification` prints a Pango
# markup body, or nothing if sudo prompts on a terminal that the user can see:
# <tty> is not `?` and the command line does not start with `sudo -A`.

width="${WIDTH:-100}"
mode="${1:?usage: sudo-prompt-text.sh dialog [prompt] | notification <tty>}"

quote() {
  if [[ "$1" =~ ^[A-Za-z0-9_./=:,@%+#-]+$ ]]; then
    printf '%s' "$1"
  else
    printf "'%s'" "${1//\'/\'\\\'\'}"
  fi
}

args=()
while IFS= read -r -d '' arg; do args+=("$arg"); done

words=()
for arg in "${args[@]}"; do words+=("$(quote "$arg")"); done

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

case "$mode" in
  dialog)
    if [ -z "$command" ]; then
      label="${2:-Authentication is required.}"
    else
      label=$(printf 'Run as root:\n\n%s\n\n%s' "$command" "${2:-Password:}")
    fi
    printf '%s' "${label//\\/\\\\}"
    ;;
  notification)
    [ "${2:-?}" = "?" ] || [ "${args[1]:-}" = -A ] || exit 0
    command="${command//&/\&amp;}"
    command="${command//</\&lt;}"
    printf '%s' "${command//>/\&gt;}"
    ;;
esac
