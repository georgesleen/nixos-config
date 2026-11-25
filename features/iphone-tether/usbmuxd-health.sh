#!/bin/sh
# Decides whether usbmuxd sees every attached iPhone. Prints one of:
#
#   none           no usbmux-capable Apple device is on the bus
#   ok             usbmuxd lists every attached device
#   missing        a device is on the bus but usbmuxd does not list it
#   unresponsive   the usbmuxd device listing failed
#
# Usage: usbmuxd-health.sh <listing-exit-status> < idevice_id-output
# USB_ROOT is the sysfs USB device directory (default /sys/bus/usb/devices).

status="${1:?usage: usbmuxd-health.sh <listing-exit-status>}"
root="${USB_ROOT:-/sys/bus/usb/devices}"

norm() { tr -d '-' | tr '[:lower:]' '[:upper:]'; }

listed=$(norm)

attached=""
for dev in "$root"/*; do
  case "${dev##*/}" in *:*) continue ;; esac
  [ "$(cat "$dev/idVendor" 2>/dev/null)" = 05ac ] || continue
  case "$(cat "$dev/idProduct" 2>/dev/null)" in
    12[9a][0-9a-f] | 190[1-5]) ;;
    *) continue ;;
  esac
  attached="$attached $(norm <"$dev/serial")"
done

if [ -z "$attached" ]; then
  echo none
elif [ "$status" -ne 0 ]; then
  echo unresponsive
else
  for serial in $attached; do
    printf '%s\n' "$listed" | grep -qxF "$serial" || {
      echo missing
      exit 0
    }
  done
  echo ok
fi
