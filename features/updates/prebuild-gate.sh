#!/bin/sh
# Decides whether the weekly prebuild may run. Prints one of:
#
#   run             a week has passed, mains power, full unmetered connectivity
#   skip-recent     the last successful prebuild is under 7 days old
#   skip-battery    no mains supply is online
#   skip-offline    NetworkManager does not report full connectivity
#   skip-metered    NetworkManager reports the link as metered
#
# Usage: prebuild-gate.sh <nm-metered> <connectivity> [last-success]
# nm-metered is NetworkManager's Metered property value. connectivity is the
# output of `nmcli networking connectivity check`. last-success is the Unix
# time of the last successful prebuild, or empty if there was none.
# PREBUILD_SYSFS is the sysfs root (default /sys). PREBUILD_NOW is the current
# Unix time (default `date +%s`).

metered="${1-}"
connectivity="${2-}"
last="${3-}"
sysfs="${PREBUILD_SYSFS:-/sys}"
now="${PREBUILD_NOW:-$(date +%s)}"
week=$((7 * 24 * 60 * 60))

mains=no
for supply in "$sysfs"/class/power_supply/*; do
  [ "$(cat "$supply/type" 2>/dev/null)" = Mains ] || continue
  [ "$(cat "$supply/online" 2>/dev/null)" = 1 ] && mains=yes
done

case "$last" in
  '' | *[!0-9]*) last=0 ;;
esac

if [ $((now - last)) -lt "$week" ]; then
  echo skip-recent
elif [ "$mains" != yes ]; then
  echo skip-battery
elif [ "$connectivity" != full ]; then
  echo skip-offline
else
  case "$metered" in
    1 | 3) echo skip-metered ;;
    *) echo run ;;
  esac
fi
