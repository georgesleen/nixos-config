#!/bin/sh
# Format `cliphist list` output for fuzzel --dmenu with PNG thumbnail icons for
# image entries, caching thumbnails by cliphist ID and pruning stale ones.
#
# Usage:
#   cliphist-menu.sh <cache-dir>
#
# Reads `cliphist list` lines (`<id>\t<preview>`) on stdin. When an image entry
# has no cached thumbnail yet, invokes `$CLIPHIST_MAKE_THUMB <id> <out-path>`
# if set. Emits fuzzel dmenu lines (with `\0icon\x1f<path>` for images).
set -eu

if [ -z "${1:-}" ]; then
  echo "usage: cliphist-menu.sh <cache-dir>" >&2
  exit 2
fi
cache_dir="$1"
mkdir -p "$cache_dir"

tab=$(printf '\t')
seen=" "

is_image() {
  case "$1" in
    '[[ binary data '*' png '*']]' \
    | '[[ binary data '*' jpg '*']]' \
    | '[[ binary data '*' jpeg '*']]' \
    | '[[ binary data '*' webp '*']]' \
    | '[[ binary data '*' gif '*']]' \
    | '[[ binary data '*' bmp '*']]' \
    | '[[ binary data '*' tiff '*']]')
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

while IFS= read -r line; do
  id=${line%%"$tab"*}
  rest=${line#*"$tab"}
  if [ "$id" != "$line" ] && is_image "$rest"; then
    case "$id" in
      '' | *[!0-9]*)
        printf '%s\n' "$line"
        continue
        ;;
    esac
    seen="${seen}${id} "
    thumb="$cache_dir/$id.png"
    if [ ! -f "$thumb" ] && [ -n "${CLIPHIST_MAKE_THUMB:-}" ]; then
      tmp="$cache_dir/.$id.$$.tmp"
      if "$CLIPHIST_MAKE_THUMB" "$id" "$tmp" >/dev/null 2>&1 && [ -s "$tmp" ]; then
        mv -f "$tmp" "$thumb"
      else
        rm -f "$tmp"
      fi
    fi
    if [ -f "$thumb" ]; then
      printf '%s\000icon\037%s\n' "$line" "$thumb"
    else
      printf '%s\n' "$line"
    fi
  else
    printf '%s\n' "$line"
  fi
done

for f in "$cache_dir"/*.png; do
  [ -e "$f" ] || continue
  base=${f##*/}
  fid=${base%.png}
  case "$seen" in
    *" $fid "*) ;;
    *) rm -f "$f" ;;
  esac
done
