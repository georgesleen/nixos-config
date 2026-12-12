#!/bin/sh
# Tests for cliphist-menu.sh using a stub thumbnail generator.
set -u
script="${1:?usage: cliphist-menu.test.sh <script> <lib>}"
. "${2:?}"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cache="$tmp/cache"
calls="$tmp/calls"
maker="$tmp/make-thumb.sh"
cat > "$maker" <<EOF
#!/bin/sh
printf '%s\n' "\$1" >> "$calls"
if [ "\$1" = "99" ]; then
  exit 1
fi
printf 'PNG:%s\n' "\$1" > "\$2"
EOF
chmod +x "$maker"

run() { CLIPHIST_MAKE_THUMB="$maker" sh "$script" "$cache"; }
# Render NUL and US (0x1f) visibly so check_eq can compare exact output.
vis() { LC_ALL=C sed 's/\x00/<NUL>/g; s/\x1f/<US>/g'; }

input=$(printf '10\t[[ binary data 45 KiB png 800x600 ]]\n9\thello\tworld\n8\t[[ binary data 12 KiB jpg 640x480 ]]\n7\t[[ binary data 4 KiB ]]\n')

out=$(printf '%s\n' "$input" | run | vis)
expected=$(printf '10\t[[ binary data 45 KiB png 800x600 ]]<NUL>icon<US>%s/10.png\n9\thello\tworld\n8\t[[ binary data 12 KiB jpg 640x480 ]]<NUL>icon<US>%s/8.png\n7\t[[ binary data 4 KiB ]]' "$cache" "$cache")
check_eq "images get icons, text and non-image binary pass through" "$expected" "$out"
check_eq "thumbnails generated once per image" "$(printf '10\n8')" "$(cat "$calls")"

# Second run uses cached thumbnails without invoking maker again.
: > "$calls"
out2=$(printf '%s\n' "$input" | run | vis)
check_eq "cached run produces identical menu" "$expected" "$out2"
check_eq "cached run does not regenerate thumbnails" "" "$(cat "$calls")"

# Evicted image thumbnail is pruned while active ones remain.
printf '10\t[[ binary data 45 KiB png 800x600 ]]\n' | run >/dev/null
check_eq "active thumbnail kept" "1" "$([ -f "$cache/10.png" ] && echo 1 || echo 0)"
check_eq "stale thumbnail pruned" "0" "$([ -f "$cache/8.png" ] && echo 1 || echo 0)"

# Failed thumbnail generation falls back to plain line and leaves no temp file.
out_fail=$(printf '99\t[[ binary data 8 KiB webp 100x100 ]]\n' | run | vis)
check_eq "failed thumbnail falls back cleanly" "$(printf '99\t[[ binary data 8 KiB webp 100x100 ]]')" "$out_fail"
check_eq "no failed thumbnail left behind" "0" "$([ -f "$cache/99.png" ] && echo 1 || echo 0)"

# Missing cache-dir argument exits non-zero.
check_exit "missing cache-dir fails" 2 sh -c 'sh "$1" 2>/dev/null' _ "$script"

finish
