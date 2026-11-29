#!/bin/sh
# Tests for stray-workspace.sh, driven by fixture get_workspaces JSON.
set -u
script="${1:?usage: stray-workspace.test.sh <script> <lib>}"
. "${2:?}"

run() { printf '%s' "$2" | sh "$script" $1; }
ws() { # <num> <name> <windows>
  nodes='[]'; [ "$3" -gt 0 ] && nodes='[{}]'
  printf '{"num":%s,"name":"%s","nodes":%s,"floating_nodes":[]}' "$1" "$2" "$nodes"
}

check_eq "a new screen's workspace 1 joins the first free group" \
  'rename workspace "1" to 21' "$(run '' "[$(ws 11 11 1),$(ws 1 1 0)]")"
check_eq "a workspace 1 with windows is kept" "" "$(run '' "[$(ws 11 11 1),$(ws 1 1 1)]")"
check_eq "group 1 is used when it is free" \
  'rename workspace "1" to 11' "$(run '' "[$(ws 1 1 0)]")"
check_eq "two strays get two groups" \
'rename workspace "1" to 11
rename workspace "2" to 31' "$(run '' "[$(ws 21 21 1),$(ws 1 1 0),$(ws 2 2 0)]")"
check_eq "the mirror workspace is left alone by default" "" \
  "$(run '' "[$(ws 11 11 1),$(ws 0 0:mirror 0)]")"
check_eq "--mirror renames a leftover empty mirror workspace" \
  'rename workspace "0:mirror" to 21' "$(run --mirror "[$(ws 11 11 1),$(ws 0 0:mirror 0)]")"
check_eq "a bare-named workspace is left alone" "" "$(run --mirror "[$(ws -1 notes 0)]")"
finish
