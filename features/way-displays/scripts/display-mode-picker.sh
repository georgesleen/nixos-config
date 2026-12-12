#!/usr/bin/env bash
# Windows-style display picker (Mod+Shift+P); "$1" picks a choice without fuzzel.
set -u

export INTERNAL="${INTERNAL:-eDP-1}"
export EXTERNAL="${EXTERNAL:-!^(DP|HDMI)-}"

choice="${1-}"
[ -n "$choice" ] || choice=$(printf 'Extend\nDuplicate\nInternal only\nExternal only\n' \
  | fuzzel --dmenu --prompt 'Display: ') || exit 0

case "$choice" in
  "Extend") mode=extend ;;
  "Duplicate") mode=duplicate ;;
  "Internal only") mode=internal-only ;;
  "External only") mode=external-only ;;
  *) exit 0 ;;
esac

LID_CLOSED=0
grep -qs closed /proc/acpi/button/lid/*/state && LID_CLOSED=1
export LID_CLOSED

outputs=$(swaymsg -t get_outputs)
if ! plan=$(printf '%s' "$outputs" | "$DISPLAY_MODE" pick "$mode" 2>&1); then
  notify-send -t 2500 -u critical "Display mode" "Cannot switch to $choice: $plan"
  exit 0
fi

systemctl --user stop "$MIRROR_UNIT" 2>/dev/null || true
printf '%s\n' "$plan" | "$APPLY_LINES"

if [ "$mode" = duplicate ]; then
  ext=$(printf '%s' "$outputs" | jq -r --arg i "$INTERNAL" '[.[] | select(.name != $i)][0].name')
  "$MIRROR_START" "$ext" || exit 0
fi

notify-send -t 1500 "Display mode" "$choice"
