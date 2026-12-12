#!/usr/bin/env bash
# Waybar battery block: counts down to the hibernate target (CRITICAL_PCT)
# rather than 0%, using single-threaded busctl UPower JSON.
set -euo pipefail

data="$("$UPOWER_BATTERY")"
if [ -z "$data" ]; then
  "$TOOLTIP_JSON" "<span color='$COLOR_MUTED'>󰂑 n/a</span>" "Battery: unavailable"
  exit 0
fi

IFS=$'\t' read -r vendor model native_path state pct_num energy energy_full energy_full_design rate capacity tte_sec ttf_sec < <(
  printf '%s\n' "$data" | jq -r '[
    .vendor, .model, .native_path, .state, .percentage,
    .energy, .energy_full, .energy_full_design, .energy_rate,
    .capacity, .time_to_empty, .time_to_full
  ] | @tsv'
)

pct="${pct_num}%"
fmt_time() { "$WAYBAR_FMT" time "$1"; }
tte_hours=""
ttf_hours=""

if [ -n "$rate" ] && awk -v r="$rate" 'BEGIN{exit (r>0.1)?0:1}'; then
  if [ -n "$energy" ] && [ -n "$energy_full" ]; then
    tte_hours="$(awk -v e="$energy" -v ef="$energy_full" -v r="$rate" -v c="$CRITICAL_PCT" \
      'BEGIN{u=e-ef*c/100; if(u<0)u=0; printf "%.2f", u/r}')"
  fi
  if [ -n "$energy_full" ] && [ -n "$energy" ]; then
    ttf_hours="$(awk -v ef="$energy_full" -v e="$energy" -v r="$rate" 'BEGIN{printf "%.2f", (ef-e)/r}')"
  fi
fi

tte_fmt="$(fmt_time "$tte_hours")"
ttf_fmt="$(fmt_time "$ttf_hours")"

# Icon tracks charge level; colour tracks whether anything is wrong, which
# is a coarser split (charging, <20%, <10%), so the two do not line up.
if [ "$state" = "charging" ]; then
  icon="󰂄"; color="$COLOR_BAT_CHARGE"; label="$pct (chg) $ttf_fmt"
elif [ "$state" = "fully-charged" ]; then
  icon="󰁹"; color="$COLOR_BATTERY"; label="$pct (full)"
elif [ "$pct_num" -le 15 ]; then
  icon="󰁺"
  color=$([ "$pct_num" -lt 10 ] && echo "$COLOR_BAT_CRIT" || echo "$COLOR_BAT_LOW")
  label="$pct $tte_fmt"
elif [ "$pct_num" -le 30 ]; then
  icon="󰁼"
  color=$([ "$pct_num" -lt 20 ] && echo "$COLOR_BAT_LOW" || echo "$COLOR_BATTERY")
  label="$pct $tte_fmt"
elif [ "$pct_num" -le 60 ]; then
  icon="󰁾"; color="$COLOR_BATTERY"; label="$pct $tte_fmt"
else
  icon="󰂁"; color="$COLOR_BATTERY"; label="$pct $tte_fmt"
fi

tooltip=""
[ -z "$native_path" ] || tooltip+="native-path: $native_path"$'\n'
[ -z "$vendor" ] || tooltip+="vendor: $vendor"$'\n'
[ -z "$model" ] || tooltip+="model: $model"$'\n'
tooltip+="state: $state"$'\n'
tooltip+="percentage: $pct"$'\n'
tooltip+="$(awk -v e="$energy" -v ef="$energy_full" -v ed="$energy_full_design" -v r="$rate" -v cap="$capacity" '
  BEGIN {
    printf "energy: %.2f Wh\nenergy-full: %.2f Wh\nenergy-full-design: %.2f Wh\nenergy-rate: %.2f W\nHealth (full/design): %.1f%%", e, ef, ed, r, cap
  }')"

if [ "$tte_sec" -gt 0 ] 2>/dev/null; then
  upower_tte="$(fmt_time "$(awk -v s="$tte_sec" 'BEGIN{printf "%.2f", s/3600}')")"
  tooltip+=$'\n'"time to empty: $upower_tte"
fi
if [ "$ttf_sec" -gt 0 ] 2>/dev/null; then
  upower_ttf="$(fmt_time "$(awk -v s="$ttf_sec" 'BEGIN{printf "%.2f", s/3600}')")"
  tooltip+=$'\n'"time to full: $upower_ttf"
fi
if [ "$state" = discharging ]; then
  tooltip+=$'\n'"Discharge countdown: $tte_fmt to ${CRITICAL_PCT}% hibernate target"
fi

for device in /sys/class/power_supply/*; do
  [ -r "$device/type" ] || continue
  read -r type < "$device/type"
  [ "$type" = Battery ] || continue
  for field in cycle_count charge_control_start_threshold charge_control_end_threshold; do
    [ -r "$device/$field" ] || continue
    read -r value < "$device/$field" || continue
    tooltip+=$'\n'"${device##*/} $field: $value"
  done
done

"$TOOLTIP_JSON" "<span color='$color'>$icon $label</span>" "$tooltip"
