#!/bin/sh
# Prints the sysfs USB port directory of each attached Framework webcam
# (32ac:001c), one per line. Reads sysfs under $SYSFS (default /sys).

sysfs="${SYSFS:-/sys}"

for dev in "$sysfs"/bus/usb/devices/*; do
  [ -r "$dev/idVendor" ] && [ -r "$dev/idProduct" ] && [ -e "$dev/port" ] || continue
  [ "$(cat "$dev/idVendor")" = 32ac ] && [ "$(cat "$dev/idProduct")" = 001c ] || continue
  readlink -f "$dev/port"
done
