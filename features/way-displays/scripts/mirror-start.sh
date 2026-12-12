#!/usr/bin/env bash
# Starts Duplicate on external output "$1": wl-mirror fullscreen on 0:mirror,
# the external's other workspaces moved to the panel, pointers kept on the panel.
set -u

export INTERNAL="${INTERNAL:-eDP-1}"
export EXTERNAL="${EXTERNAL:-!^(DP|HDMI)-}"
ext="$1"

poll() {
  for _ in $(seq 50); do
    "$@" && return 0
    sleep 0.1
  done
  return 1
}

both_active() {
  swaymsg -t get_outputs | jq -e --arg i "$INTERNAL" --arg e "$ext" \
    'any(.[]; .name == $i and .active) and any(.[]; .name == $e and .active)' >/dev/null
}

mirror_mapped() {
  swaymsg -t get_tree | jq -e 'any(.. | objects; .app_id? == "at.yrlf.wl_mirror")' >/dev/null
}

fail() {
  notify-send -t 2500 -u critical "Display mode" "Duplicate: $1"
  systemctl --user stop "$MIRROR_UNIT" 2>/dev/null
  exit 1
}

poll both_active || fail "$ext did not turn on"
back=$(swaymsg -t get_workspaces | jq -r '.[] | select(.focused)
  | if .num >= 1 then "workspace number \(.num)" else "workspace \"\(.name)\"" end')
: > "$MIRROR_MOVED"

# wl-mirror maps onto the active workspace of its fullscreen output.
swaymsg "workspace $MIRROR_WORKSPACE output \"$ext\"; workspace $MIRROR_WORKSPACE" >/dev/null
systemd-run --user --collect --quiet --unit="$MIRROR_UNIT" \
  --setenv=INTERNAL="$INTERNAL" --setenv=EXTERNAL="$EXTERNAL" \
  -p "ExecStopPost=$MIRROR_STOP $ext" \
  wl-mirror --fullscreen-output "$ext" "$INTERNAL" \
  || fail "wl-mirror did not start"

poll mirror_mapped || fail "the wl-mirror window did not appear"

swaymsg -t get_workspaces \
  | jq -r --arg e "$ext" '.[] | select(.output == $e and .num >= 1) | .num' > "$MIRROR_MOVED"
while IFS= read -r n; do
  swaymsg "workspace number $n; move workspace to output \"$INTERNAL\"" >/dev/null
done < "$MIRROR_MOVED"

for t in pointer touchpad; do
  swaymsg "input type:$t map_to_output \"$INTERNAL\"" >/dev/null
done
swaymsg "$back" >/dev/null
