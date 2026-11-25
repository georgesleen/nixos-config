#!/bin/sh
# Tests for usbmuxd-health.sh against a fixture sysfs tree.
set -u
script="${1:?usage: usbmuxd-health.test.sh <script> <lib>}"
. "${2:?}"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# dev <name> <vendor> <product> <serial>
dev() {
  mkdir -p "$tmp/$1"
  echo "$2" >"$tmp/$1/idVendor"
  echo "$3" >"$tmp/$1/idProduct"
  echo "$4" >"$tmp/$1/serial"
}
# h <listing-status> <listing>
h() { printf '%s\n' "$2" | USB_ROOT="$tmp" sh "$script" "$1"; }

udid=00008101-00042D0E22D8001E

check_eq "an empty bus needs nothing" "none" "$(h 0 '')"
dev 3-1 046d c52b ABC
check_eq "a non-Apple device is ignored" "none" "$(h 0 '')"
dev 3-2 05ac 8104 XYZ
check_eq "an Apple non-iPhone device is ignored" "none" "$(h 0 '')"
mkdir -p "$tmp/3-3:4.2"
check_eq "interface directories are ignored" "none" "$(h 0 '')"

dev 3-3 05ac 12a8 0000810100042D0E22D8001E
check_eq "a listed iPhone is ok (UDID dash ignored)" "ok" "$(h 0 "$udid")"
check_eq "a listing in lowercase still matches" "ok" "$(h 0 "$(echo "$udid" | tr 'A-F' 'a-f')")"
check_eq "an attached iPhone absent from the listing is missing" "missing" "$(h 0 '')"
check_eq "a listing of another device is missing" "missing" "$(h 0 00008101-FFFFFFFFFFFFFFFF)"
check_eq "a failed listing is unresponsive" "unresponsive" "$(h 1 '')"

dev 3-4 05ac 12ab 1111111111111111111111111111111111111111
check_eq "one of two devices unlisted is missing" "missing" "$(h 0 "$udid")"
check_eq "both devices listed is ok" "ok" "$(h 0 "$udid
1111111111111111111111111111111111111111")"
finish
