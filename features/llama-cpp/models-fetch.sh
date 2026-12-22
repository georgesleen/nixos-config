#!/bin/sh
# Prints the manifest lines whose file is missing under $MODELS_DIR.
#
# Reads `url<TAB>relative-path` lines on stdin. Rejects absolute paths and
# `..` components, and exits 2 on such a line.
set -u
dir="${MODELS_DIR:?MODELS_DIR is required}"
tab="$(printf '\t')"
status=0
while IFS="$tab" read -r url path || [ -n "$url" ]; do
  [ -z "$url" ] && continue
  case "/$path/" in
    //* | */../*)
      echo "models-fetch: unsafe path: $path" >&2
      status=2
      continue
      ;;
  esac
  [ -f "$dir/$path" ] || printf '%s\t%s\n' "$url" "$path"
done
exit "$status"
