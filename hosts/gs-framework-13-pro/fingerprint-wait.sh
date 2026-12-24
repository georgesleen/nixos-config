#!/bin/sh
# Turns `dbus-monitor --system` output for net.reactivated.Fprint.Device on
# stdin into reader states, printing `on <bus name>` while a verify that this
# D-Bus client started waits for a finger, and `off` once it ends. Repeated
# states are printed once.

state=off
status=0
client=

emit() {
  [ "$1" = "$state" ] && return
  state="$1"
  if [ "$state" = on ]; then echo "on $client"; else echo off; fi
}

while IFS= read -r line; do
  case "$line" in
    "method call"*"member=VerifyStart"*)
      status=0
      client="${line#*sender=}"
      client="${client%% *}"
      ;;
    *"member=VerifyFingerSelected"*) status=0; emit on ;;
    *"member=VerifyStatus"*) status=1 ;;
    *"member=VerifyStop"* | *"member=Release"*) status=0; emit off ;;
    *" boolean true")
      [ "$status" = 1 ] && emit off
      status=0
      ;;
    *" boolean false") status=0 ;;
    "signal "* | "method "*) status=0 ;;
  esac
done
