#!/bin/sh
# Tests for airplane.sh, driven by fixture `rfkill --json` input.
set -u
script="${1:?usage: airplane.test.sh <script> <lib>}"
. "${2:?}"

run() { printf '%s' "$1" | COLOR="#ffffff" sh "$script" | jq -r "$2"; }
dev() { # <id> <type> <name> <soft> <hard>
  printf '{"id":%s,"type":"%s","device":"%s","soft":"%s","hard":"%s"}' "$1" "$2" "$3" "$4" "$5"
}
rf() { printf '{"rfkilldevices":[%s]}' "$1"; }

check_eq "hidden when all radios unblocked" "" \
  "$(run "$(rf "$(dev 0 bluetooth hci0 unblocked unblocked),$(dev 1 wlan phy0 unblocked unblocked)")" '.text')"

check_eq "hidden when only bluetooth is blocked" "" \
  "$(run "$(rf "$(dev 0 bluetooth hci0 blocked unblocked),$(dev 1 wlan phy0 unblocked unblocked)")" '.text')"

check_eq "hidden when no wlan device exists" "" \
  "$(run "$(rf "$(dev 0 bluetooth hci0 blocked unblocked)")" '.text')"

check_eq "airplane icon when wifi and bluetooth are both soft-blocked" "<span color=\"#ffffff\">󰀝</span>" \
  "$(run "$(rf "$(dev 0 bluetooth hci0 blocked unblocked),$(dev 1 wlan phy0 blocked unblocked)")" '.text')"

check_eq "airplane + bluetooth icon when wifi blocked and bluetooth unblocked" "<span color=\"#ffffff\">󰀝 󰂯</span>" \
  "$(run "$(rf "$(dev 0 bluetooth hci0 unblocked unblocked),$(dev 1 wlan phy0 blocked unblocked)")" '.text')"

check_eq "tooltip notes bluetooth on in partial airplane mode" \
  "Airplane mode (Bluetooth on)" \
  "$(run "$(rf "$(dev 0 bluetooth hci0 unblocked unblocked),$(dev 1 wlan phy0 blocked unblocked)")" '.tooltip | split("\n")[0]')"

check_eq "hard-blocked wifi triggers airplane mode and reports hard block" \
  "Wi-Fi (phy0): blocked (hard)" \
  "$(run "$(rf "$(dev 1 wlan phy0 unblocked blocked)")" '.tooltip | split("\n")[1]')"

finish
