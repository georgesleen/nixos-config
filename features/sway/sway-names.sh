#!/bin/sh
# State files for workspace labels and group names, which the Waybar workspace
# strip reads.
#
# Usage:
#   sway-names.sh get <key>           value for <key> in the state file on stdin
#   sway-names.sh set <key> [value]   the state file on stdin with <key> set,
#                                     or removed when value is empty
#
# State files hold one `<key> <value>` per line, sorted by key. Values are
# cleaned of quotes, backslashes, semicolons and line breaks.

clean() { printf '%s' "$1" | tr -d '"\\;\n\r' | tr -s ' \t' '  ' | sed 's/^ //; s/ $//'; }

case "${1-}" in
  get)
    key="${2:?key}"
    awk -v k="$key" '$1 == k { sub(/^[^ ]+ /, ""); print; exit }'
    ;;
  set)
    key="${2:?key}"
    value=$(clean "${3-}")
    { awk -v k="$key" '$1 != k && NF >= 2'; [ -n "$value" ] && printf '%s %s\n' "$key" "$value"; } \
      | sort -n -k1,1
    ;;
  *)
    echo "usage: sway-names.sh get|set ..." >&2
    exit 2
    ;;
esac
