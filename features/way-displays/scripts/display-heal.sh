#!/usr/bin/env bash
# Turns the panel back on after an unplug, ends a mirror that lost a side,
# renames stray workspaces, refreshes the wallpaper (if any output is active),
# and kicks waybar-heal.
set -u

export INTERNAL="${INTERNAL:-eDP-1}"
export EXTERNAL="${EXTERNAL:-!^(DP|HDMI)-}"

outputs=$(swaymsg -t get_outputs)
printf '%s' "$outputs" | "$DISPLAY_MODE" heal | "$APPLY_LINES"

if systemctl --user is-active --quiet "$MIRROR_UNIT" \
  && ! printf '%s' "$outputs" | jq -e --arg i "$INTERNAL" \
    '[.[] | select(.active)] | any(.name == $i) and any(.name != $i)' >/dev/null; then
  systemctl --user stop "$MIRROR_UNIT"
fi

swaymsg -t get_workspaces | "$STRAY_WORKSPACE" | "$SWAY_LINES"

# Skip wallpaper refresh when zero outputs are active (e.g. lid-closed undock).
if printf '%s' "$outputs" | jq -e 'any(.[]; .active)' >/dev/null; then
  systemctl --user restart wallpaper-refresh.service
fi

if [ "${WAYBAR_ENABLED:-0}" = 1 ]; then
  systemctl --user restart --no-block waybar-heal.service || true
fi
