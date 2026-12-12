#!/usr/bin/env bash
# Drives every display-mode-picker choice and an unplug against the live sway
# session, on a headless output that stands in for an external, and checks
# what sway reports after each step.
#
# Usage: smoke.sh (from `make smoke-displays`; lid open, no external plugged)

set -u
. "$(dirname "$0")/../../tests/lib.sh"

export INTERNAL=eDP-1 EXTERNAL='!^HEADLESS-'
unit=display-mirror

outputs() { swaymsg -t get_outputs; }
active() { outputs | jq -e --arg o "$1" 'any(.[]; .name == $o and .active)' >/dev/null; }
inactive() { ! active "$1"; }
ws_on() { swaymsg -t get_workspaces | jq -r --arg o "$1" '[.[] | select(.output == $o) | .name] | sort | join(" ")'; }
grouped_on() { swaymsg -t get_workspaces | jq -e --arg o "$1" '[.[] | select(.output == $o)] | length > 0 and all(.num >= 10)' >/dev/null; }
mirror_at() { # prints "<workspace> <output>" of the wl-mirror window
  swaymsg -t get_tree | jq -r '.. | objects | select(.type == "output") | .name as $o
    | .nodes[] | .name as $w | select(any(.. | objects; .app_id? == "at.yrlf.wl_mirror")) | "\($w) \($o)"'
}
mirror_on() { [ "$(mirror_at)" = "0:mirror $1" ]; }
no_mirror_ws() { ! swaymsg -t get_workspaces | jq -e 'any(.[]; .name == "0:mirror")' >/dev/null; }
unit_on() { systemctl --user is-active --quiet "$unit"; }
unit_off() { ! unit_on; }
focus_on_panel() { swaymsg -t get_workspaces | jq -e --arg i "$INTERNAL" 'any(.[]; .focused and .output == $i)' >/dev/null; }
bar_mapped() { [ -z "$({ outputs; swaymsg -t get_workspaces; } | sh "$(dirname "$0")/../waybar/bar-health.sh")" ]; }

# wait_for <description> <command...>: passes once the command succeeds, within 5 s.
wait_for() {
  desc="$1"; shift
  for _ in $(seq 50); do
    if "$@"; then check_eq "$desc" ok ok; return; fi
    sleep 0.1
  done
  check_eq "$desc" ok "timed out on: $*"
}

plug() {
  before=$(outputs | jq -r '[.[].name] | sort | join(" ")')
  swaymsg create_output >/dev/null
  ext=$(outputs | jq -r --arg b "$before" '.[] | .name as $n | select($b | split(" ") | index($n) | not) | $n')
  wait_for "$ext plugs in and turns on" active "$ext"
}
unplug() { swaymsg output "$ext" unplug >/dev/null; }
pick() { display-mode-picker "$1"; }

cleanup() {
  systemctl --user stop "$unit" 2>/dev/null
  for o in $(outputs | jq -r '.[] | select(.name | startswith("HEADLESS-")) | .name'); do
    swaymsg output "$o" unplug >/dev/null
  done
  way-displays -d DISABLED "$INTERNAL" >/dev/null
  way-displays -d DISABLED "$EXTERNAL" >/dev/null
}
trap cleanup EXIT

if grep -qs closed /proc/acpi/button/lid/*/state; then
  echo "smoke.sh: open the lid first" >&2; exit 2
fi
if outputs | jq -e --arg i "$INTERNAL" 'any(.[]; .name != $i)' >/dev/null; then
  echo "smoke.sh: unplug every external first" >&2; exit 2
fi

echo "# plug in"
plug
wait_for "the new screen's workspace belongs to a group" grouped_on "$ext"

echo "# Duplicate, then Extend"
pick Duplicate
wait_for "the mirror unit runs" unit_on
wait_for "wl-mirror is on 0:mirror on the external" mirror_on "$ext"
check_eq "the external holds only the mirror workspace" "0:mirror" "$(ws_on "$ext")"
wait_for "focus stays on the panel" focus_on_panel
pick Extend
wait_for "Extend stops the mirror" unit_off
wait_for "the mirror workspace is gone" no_mirror_ws
wait_for "the external shows a group workspace again" grouped_on "$ext"

echo "# Duplicate, then unplug"
pick Duplicate
wait_for "the mirror unit runs again" unit_on
unplug
wait_for "unplug stops the mirror" unit_off
wait_for "the panel stays on" active "$INTERNAL"
wait_for "no mirror workspace is left" no_mirror_ws

echo "# External only, then unplug"
plug
pick "External only"
wait_for "External only turns the panel off" inactive "$INTERNAL"
unplug
wait_for "unplug turns the panel back on" active "$INTERNAL"

echo "# Internal only, Extend, unplug"
plug
pick "Internal only"
wait_for "Internal only turns the external off" inactive "$ext"
pick Extend
wait_for "Extend turns the external back on" active "$ext"
unplug
wait_for "the panel is on after the unplug" active "$INTERNAL"
wait_for "every active output has a mapped bar" bar_mapped

finish
