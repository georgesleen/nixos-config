#!/usr/bin/env bash
# Waybar watts block: UPower battery energy rate + hardware power policy tooltip.
set -euo pipefail

tooltip="Battery power: unavailable"
text="<span color='$COLOR_MUTED'>󱐋 n/a</span>"
data="$("$UPOWER_BATTERY")"

if [ -n "$data" ]; then
  IFS=$'\t' read -r state rate_num < <(printf '%s\n' "$data" | jq -r '[.state, .energy_rate] | @tsv')
  rate=$(awk -v r="$rate_num" 'BEGIN{printf "%.2f W", r}')
  text="<span color='$COLOR_POWER'>󱐋 $rate</span>"
  tooltip="Battery state: $state"$'\n'"Battery energy rate: $rate (not wall power)"
fi

policy="$("$POWER_POLICY")"
[ -z "$policy" ] || tooltip+=$'\n\n'"$policy"

"$TOOLTIP_JSON" "$text" "$tooltip"
