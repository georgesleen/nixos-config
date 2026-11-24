#!/bin/sh
# Fixture tests for firmware-updates.sh, shaped like `fwupdmgr get-updates --json`.
set -u
script="${1:?usage: firmware-updates.test.sh <script> <lib>}"
. "${2:?}"

run() { printf '%s' "$1" | sh "$script"; }
tab=$(printf '\t')

bios='{"Name":"System Firmware","Version":"0.0.3.2","Flags":["updatable","needs-reboot"],
  "Releases":[{"Version":"0.0.3.4","Flags":["trusted-metadata","is-upgrade"]}]}'
fingerprint='{"Name":"Fingerprint Sensor","Version":"01000256","Flags":["updatable"],
  "Releases":[{"Version":"01000334","Flags":["is-upgrade"]}]}'
dbx='{"Name":"UEFI dbx","Version":"20250902","Flags":["needs-reboot"],
  "Releases":[{"Version":"20260707","Flags":["is-upgrade"]},{"Version":"20260402","Flags":["is-upgrade"]}]}'
downgrade='{"Name":"Touchpad","Version":"0x1310","Flags":["updatable"],
  "Releases":[{"Version":"0x1300","Flags":["is-downgrade"]}]}'

check_eq "a reboot-only update is marked reboot" \
  "System Firmware${tab}0.0.3.2${tab}0.0.3.4${tab}reboot" "$(run "{\"Devices\":[$bios]}")"
check_eq "a live update is marked live" \
  "Fingerprint Sensor${tab}01000256${tab}01000334${tab}live" "$(run "{\"Devices\":[$fingerprint]}")"
check_eq "the newest of several releases is offered" \
  "UEFI dbx${tab}20250902${tab}20260707${tab}reboot" "$(run "{\"Devices\":[$dbx]}")"
check_eq "a downgrade is not offered" "" "$(run "{\"Devices\":[$downgrade]}")"
check_eq "every device with an upgrade gets a line" "2" \
  "$(run "{\"Devices\":[$bios,$downgrade,$fingerprint]}" | wc -l | tr -d ' ')"
check_eq "no devices prints nothing" "" "$(run '{"Devices":[]}')"
check_eq "empty input prints nothing" "" "$(run '')"
check_eq "a no-updates message prints nothing" "" "$(run 'No updates available')"
finish
