#!/usr/bin/env bash
# Prints the Pango text for the sudo password dialog.
#
# Reads the NUL-separated command line of the sudo process on stdin and takes
# sudo's own prompt as $1.

args=()
while IFS= read -r -d '' arg; do args+=("$arg"); done

escape() {
  local s="${1//&/'&amp;'}"
  s="${s//</'&lt;'}"
  printf '%s' "${s//>/'&gt;'}"
}

if [ "${#args[@]}" -eq 0 ]; then
  escape "${1:-Authentication is required.}"
  exit 0
fi

command=$(printf '%q ' "${args[@]}")
printf 'Run as root:\n\n<tt>%s</tt>\n\n%s' "$(escape "${command% }")" "$(escape "${1:-Password:}")"
