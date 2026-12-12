#!/usr/bin/env bash
# Ends Duplicate on external output "$1": undoes pointer mapping and returns
# workspaces that mirror-start moved from the external to the panel.
set -u

export INTERNAL="${INTERNAL:-eDP-1}"
export EXTERNAL="${EXTERNAL:-!^(DP|HDMI)-}"
ext="$1"

for t in pointer touchpad; do
  swaymsg "input type:$t map_to_output *" >/dev/null
done

touch "$MIRROR_MOVED"
if swaymsg -t get_outputs | jq -e --arg e "$ext" 'any(.[]; .name == $e and .active)' >/dev/null; then
  back=$(swaymsg -t get_workspaces | jq -r '.[] | select(.focused)
    | if .num >= 1 then "workspace number \(.num)" else "workspace \"\(.name)\"" end')
  while IFS= read -r n; do
    swaymsg "workspace number $n; move workspace to output \"$ext\"" >/dev/null
  done < "$MIRROR_MOVED"
  swaymsg -t get_workspaces | "$STRAY_WORKSPACE" --mirror | "$SWAY_LINES"
  swaymsg "$back" >/dev/null
fi
rm -f "$MIRROR_MOVED"
