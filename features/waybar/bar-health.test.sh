#!/bin/sh
# Tests for bar-health.sh, driven by fixture get_outputs + get_workspaces JSON.
set -u
script="${1:?usage: bar-health.test.sh <script> <lib>}"
. "${2:?}"

run() { printf '%s\n%s\n' "$1" "$2" | sh "$script"; }

out() { # <name> <active> <power> <w> <h>
  printf '{"name":"%s","active":%s,"power":%s,"rect":{"x":0,"y":0,"width":%s,"height":%s}}' \
    "$1" "$2" "$3" "$4" "$5"
}
ws() { # <output> <visible> <y> <w> <h>
  printf '{"output":"%s","visible":%s,"rect":{"x":0,"y":%s,"width":%s,"height":%s}}' \
    "$1" "$2" "$3" "$4" "$5"
}

check_eq "healthy top bar reserves exclusive zone" "" \
  "$(run "[$(out eDP-1 true true 1645 1097)]" "[$(ws eDP-1 true 30 1645 1067)]")"

check_eq "unmapped bar leaves workspace spanning full output" "eDP-1" \
  "$(run "[$(out eDP-1 true true 1645 1097)]" "[$(ws eDP-1 true 0 1645 1097)]")"

check_eq "only the output missing its bar is reported" "DP-5" \
  "$(run "[$(out eDP-1 true true 1645 1097),$(out DP-5 true true 1920 1080)]" \
         "[$(ws eDP-1 true 30 1645 1067),$(ws DP-5 true 0 1920 1080)]")"

check_eq "inactive output is ignored" "" \
  "$(run "[$(out eDP-1 false true 1645 1097)]" "[$(ws eDP-1 true 0 1645 1097)]")"

check_eq "powered-off output (power=false) is ignored" "" \
  "$(run "[$(out eDP-1 true false 1645 1097)]" "[$(ws eDP-1 true 0 1645 1097)]")"

check_eq "powered-off output (dpms=false, no power field) is ignored" "" \
  "$(run '[{"name":"eDP-1","active":true,"dpms":false,"rect":{"x":0,"y":0,"width":1645,"height":1097}}]' \
         "[$(ws eDP-1 true 0 1645 1097)]")"

check_eq "output with no visible workspace is ignored" "" \
  "$(run "[$(out eDP-1 true true 1645 1097)]" "[$(ws eDP-1 false 0 1645 1097)]")"

check_eq "hidden workspace on output does not mask healthy visible one" "" \
  "$(run "[$(out eDP-1 true true 1645 1097)]" \
         "[$(ws eDP-1 false 0 1645 1097),$(ws eDP-1 true 30 1645 1067)]")"

finish
