#!/bin/sh
# Tests for sway-state.sh, driven by fixture workspace JSON and state files.
set -u
script="${1:?usage: sway-state.test.sh <script> <lib>}"
. "${2:?}"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

run() { sh "$script" "$@"; }

# get / set
printf '2 pcb\n10 old\n' > "$tmp/g"
check_eq "get reads a value with spaces" "sim rig" "$(printf '3 sim rig\n' | run get 3)"
check_eq "get of a missing key is empty" "" "$(run get 7 < "$tmp/g")"
check_eq "get matches the whole key, not a prefix" "" "$(printf '21 x\n' | run get 2)"
check_eq "set adds and sorts numerically" "2 pcb
3 sim
10 old" "$(run set 3 sim < "$tmp/g")"
check_eq "set replaces an existing key" "2 board
10 old" "$(run set 2 board < "$tmp/g")"
check_eq "empty value removes the key" "10 old" "$(run set 2 '' < "$tmp/g")"
check_eq "set cleans the value" "2 a b" "$(run set 2 ' a  "b ' < "$tmp/g" | head -1)"
check_eq "set on an empty file" "4 x" "$(printf '' | run set 4 x)"
check_exit "unknown subcommand exits 2" 2 run bogus

finish
