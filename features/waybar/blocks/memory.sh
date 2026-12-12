#!/usr/bin/env bash
# Waybar memory block: RAM and swap used/available in binary GiB.
set -euo pipefail

total=0 available=0 swap_total=0 swap_available=0
while read -r key value unit; do
  case "$key" in
    MemTotal:) total=$((value * 1024)) ;;
    MemAvailable:) available=$((value * 1024)) ;;
    SwapTotal:) swap_total=$((value * 1024)) ;;
    SwapFree:) swap_available=$((value * 1024)) ;;
  esac
done < /proc/meminfo

used=$((total - available))
swap_used=$((swap_total - swap_available))
percentage=$((100 * used / total))
swap_percentage=0
if [ "$swap_total" -gt 0 ]; then
  swap_percentage=$((100 * swap_used / swap_total))
fi

label="$("$FMT_BYTES" "$used" "$total")"
swap_label="$("$FMT_BYTES" "$swap_used" "$swap_total")"
available_label="$("$FMT_BYTES" "$available")"
swap_available_label="$("$FMT_BYTES" "$swap_available")"

tooltip="RAM used: $label ($percentage%)"
tooltip+=$'\n'"Available: $available_label"
tooltip+=$'\n'"Swap used: $swap_label ($swap_percentage%)"
tooltip+=$'\n'"Swap available: $swap_available_label"

"$TOOLTIP_JSON" "󰒋 $label" "$tooltip"
