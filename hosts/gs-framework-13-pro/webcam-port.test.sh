#!/bin/sh
# Fixture tests for webcam-port.sh against a fake sysfs tree.
set -u
script="${1:?usage: webcam-port.test.sh <script> <lib>}"
. "${2:?usage: webcam-port.test.sh <script> <lib>}"

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT

# device <name> <vendor> <product> <port>
device() {
  hub="$root/devices/usb3/3-0:1.0"
  mkdir -p "$hub/$4" "$root/devices/usb3/$1" "$root/bus/usb/devices"
  printf '%s\n' "$2" > "$root/devices/usb3/$1/idVendor"
  printf '%s\n' "$3" > "$root/devices/usb3/$1/idProduct"
  ln -s "../3-0:1.0/$4" "$root/devices/usb3/$1/port"
  ln -s "../../../devices/usb3/$1" "$root/bus/usb/devices/$1"
}

run() { SYSFS="$root" sh "$script"; }

check_eq "no webcam prints nothing" "" "$(run)"

device 3-7 27c6 609c usb3-port7
check_eq "other devices are ignored" "" "$(run)"

device 3-6 32ac 001c usb3-port6
check_eq "the webcam's port is printed" "$(readlink -f "$root/devices/usb3/3-0:1.0/usb3-port6")" "$(run)"

device 3-1 32ac 0006 usb3-port1
check_eq "another Framework device is ignored" "$(readlink -f "$root/devices/usb3/3-0:1.0/usb3-port6")" "$(run)"

finish
