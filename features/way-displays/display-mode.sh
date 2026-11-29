#!/bin/sh
# Turns a display action into way-displays arguments, one invocation per line,
# reading `swaymsg -t get_outputs` JSON on stdin. Refusals print a reason on
# stderr and exit 1, so nothing is applied.
#
# Usage: display-mode.sh pick <extend|duplicate|internal-only|external-only>
#        display-mode.sh swap
#        display-mode.sh heal
#
# `heal` prints the overrides to drop once no external is connected, so an
# unplug never leaves the panel off. LID_CLOSED=1 means the internal panel is
# shut. INTERNAL names the panel and EXTERNAL is the way-displays pattern for
# every other output. JQ overrides the jq binary.

internal="${INTERNAL:-eDP-1}"
external="${EXTERNAL:-!^(DP|HDMI)-}"

action="${1-}"
choice="${2-}"
jq_bin="${JQ:-jq}"
outputs=$(cat)

# First connected external, active or not; empty when none is plugged in.
ext=$(printf '%s' "$outputs" \
  | "$jq_bin" -r --arg i "$internal" '[.[] | select(.name != $i)][0].name // empty')
active() {
  printf '%s' "$outputs" | "$jq_bin" -e --arg o "$1" \
    'any(.[]; .name == $o and .active)' >/dev/null
}

refuse() { echo "$1" >&2; exit 1; }

case "$action" in
  pick)
    case "$choice" in
      extend)
        echo "-d DISABLED $internal"
        echo "-d DISABLED $external"
        ;;
      duplicate)
        [ -n "$ext" ] || refuse "no external display connected"
        [ "${LID_CLOSED:-0}" = 1 ] && refuse "lid is closed; nothing to duplicate"
        echo "-d DISABLED $internal"
        echo "-d DISABLED $external"
        ;;
      internal-only)
        [ "${LID_CLOSED:-0}" = 1 ] && refuse "lid is closed; the internal panel is off"
        # Enable before disabling, so no step leaves every output off.
        echo "-d DISABLED $internal"
        echo "-s DISABLED $external"
        ;;
      external-only)
        [ -n "$ext" ] || refuse "no external display connected"
        echo "-d DISABLED $external"
        echo "-s DISABLED $internal"
        ;;
      *) echo "usage: display-mode.sh pick extend|duplicate|internal-only|external-only" >&2; exit 2 ;;
    esac
    ;;
  swap)
    { [ -n "$ext" ] && active "$ext" && active "$internal"; } \
      || refuse "needs the internal panel and an external both on"
    edp_x=$(printf '%s' "$outputs" \
      | "$jq_bin" -r --arg i "$internal" '.[] | select(.name == $i) | .rect.x')
    if [ "$edp_x" = 0 ]; then
      echo "-s ORDER $external $internal"
    else
      echo "-s ORDER $internal $external"
    fi
    ;;
  heal)
    if [ -z "$ext" ]; then
      echo "-d DISABLED $internal"
      echo "-d DISABLED $external"
    fi
    ;;
  *)
    echo "usage: display-mode.sh pick <mode>|swap|heal" >&2
    exit 2
    ;;
esac
