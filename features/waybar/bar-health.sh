#!/bin/sh
# Prints each active, powered-on sway output whose visible workspace spans the
# full output rect (i.e. no exclusive bar is mapped on it).
#
# Reads two JSON arrays on stdin: `swaymsg -t get_outputs` followed by
# `swaymsg -t get_workspaces`. JQ overrides the jq binary.

"${JQ:-jq}" -rs '
  .[0] as $outputs | .[1] as $workspaces
  | ([ $workspaces[] | select(.visible) | {key: .output, value: .rect} ] | from_entries) as $vis
  | $outputs[]
  | select(.active and (if has("power") then .power elif has("dpms") then .dpms else true end))
  | . as $o
  | ($vis[$o.name] // null) as $w
  | select($w != null and $w.width >= $o.rect.width and $w.height >= $o.rect.height)
  | $o.name
'
