#!/bin/sh
# Tests for upower-parse.sh, driven by fixture busctl --json=short GetAll JSON.
set -u
script="${1:?usage: upower-parse.test.sh <script> <lib>}"
. "${2:?}"

run() { printf '%s' "$1" | sh "$script" | jq -r "$2"; }

sample='{
  "type": "a{sv}",
  "data": [{
    "Vendor": {"type": "s", "data": "ATC"},
    "Model": {"type": "s", "data": "FRANEDA"},
    "NativePath": {"type": "s", "data": "BAT1"},
    "State": {"type": "u", "data": 2},
    "Percentage": {"type": "d", "data": 66.4},
    "Energy": {"type": "d", "data": 49.22},
    "EnergyFull": {"type": "d", "data": 74.04},
    "EnergyFullDesign": {"type": "d", "data": 72.57},
    "EnergyRate": {"type": "d", "data": 4.71},
    "Capacity": {"type": "d", "data": 100.0},
    "TimeToEmpty": {"type": "x", "data": 37638},
    "TimeToFull": {"type": "x", "data": 0}
  }]
}'

check_eq "state 2 maps to discharging" "discharging" "$(run "$sample" '.state')"
check_eq "percentage rounds to integer" "66" "$(run "$sample" '.percentage')"
check_eq "vendor/model/native_path extracted" "ATC/FRANEDA/BAT1" \
  "$(run "$sample" '"\(.vendor)/\(.model)/\(.native_path)"')"
check_eq "energy and rate extracted" "49.22/74.04/4.71" \
  "$(run "$sample" '"\(.energy)/\(.energy_full)/\(.energy_rate)"')"
check_eq "state 1 maps to charging" "charging" \
  "$(run '{"data":[{"State":{"data":1}}]}' '.state')"
check_eq "state 4 maps to fully-charged" "fully-charged" \
  "$(run '{"data":[{"State":{"data":4}}]}' '.state')"
check_eq "out-of-range state falls back to unknown" "unknown" \
  "$(run '{"data":[{"State":{"data":99}}]}' '.state')"
check_eq "missing fields default safely" "unknown/0/0" \
  "$(run '{"data":[{}]}' '"\(.state)/\(.percentage)/\(.energy_rate)"')"

finish
