#!/usr/bin/env bash
# Restarts usbmuxd when it does not list an attached iPhone within 30 s.

state=none
for _ in $(seq 15); do
  listing=$(timeout 5 idevice_id -l 2>/dev/null) && rc=0 || rc=$?
  state=$(printf '%s\n' "$listing" | sh "$decide" "$rc")
  case "$state" in ok | none) exit 0 ;; esac
  sleep 2
done

echo "usbmuxd is $state; capturing its state, then restarting it"
pid=$(systemctl show -p MainPID --value usbmuxd.service)
if [ "$pid" -gt 0 ]; then
  ps -L -o tid,stat,time,wchan:32,comm -p "$pid" || true
  for task in /proc/"$pid"/task/*; do
    echo "--- kernel stack of thread ${task##*/}"
    cat "$task/stack" || true
  done
  eu-stack -p "$pid" || true
fi
systemctl restart usbmuxd.service
