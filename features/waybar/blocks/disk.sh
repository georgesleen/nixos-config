#!/usr/bin/env bash
# Waybar disk block: deduplicated local filesystems in binary GiB/TiB + lsblk models.
set -euo pipefail

# Exclude virtual FUSE mounts and tolerate partial df failures so a stale mount does not hide the pill.
filesystems="$((df -B1 -l \
  -x tmpfs -x devtmpfs -x efivarfs -x squashfs -x overlay \
  -x fuse.gvfsd-fuse -x fuse.portal \
  --output=source,used,size,avail 2>/dev/null || true) \
  | awk 'NR>1 && $2 ~ /^[0-9]+$/ && $3 ~ /^[0-9]+$/ && $4 ~ /^[0-9]+$/ && $3 > 0 && !seen[$1]++ {print}')"

read -r used_b total_b < <(printf '%s\n' "$filesystems" \
  | awk '{u+=$2; t+=$3} END{printf "%.0f %.0f\n", u, t}')

label="$("$FMT_BYTES" "$used_b" "$total_b")"
tooltip="Mounted filesystems"

while read -r source used total available; do
  [ -n "$source" ] || continue
  details="$("$FMT_BYTES" "$used" "$total")"
  free="$("$FMT_BYTES" "$available")"
  tooltip+=$'\n'"$source: $details used/total; $free available"
  block_source="${source%%\[*}"
  if [ -b "$block_source" ]; then
    models="$(lsblk --json --inverse --paths --output NAME,MODEL "$block_source" |
      jq -r '[.blockdevices[] | recurse(.children[]?) |
        .model // empty | gsub("^\\s+|\\s+$"; "") |
        select(. != "")] | unique | join(", ")')"
    [ -z "$models" ] || tooltip+=$'\n'"Storage model: $models"
  fi
done <<< "$filesystems"

"$TOOLTIP_JSON" "<span color='$COLOR_DISK'>󰋊 $label</span>" "$tooltip"
