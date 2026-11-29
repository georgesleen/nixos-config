#!/bin/sh
# Prints the swaymsg commands that rename each empty workspace numbered 1-9 to
# slot 1 of a group with no workspaces, reading `swaymsg -t get_workspaces`
# JSON on stdin.
#
# Usage: stray-workspace.sh [--mirror]
#
# `--mirror` also renames an empty `0:mirror`. JQ overrides the jq binary.

lo=1
[ "${1-}" = --mirror ] && lo=0

"${JQ:-jq}" -r --argjson lo "$lo" '
  ([.[] | select(.num >= 10) | .num / 10 | floor] | unique) as $used
  | [range(1; 10) | select(. as $g | $used | index($g) | not)] as $free
  | [.[] | select(.num >= $lo and .num < 10
                  and (.nodes | length) == 0 and (.floating_nodes | length) == 0)]
  | to_entries[]
  | select(.key < ($free | length))
  | "rename workspace \"\(.value.name)\" to \($free[.key])1"
'
