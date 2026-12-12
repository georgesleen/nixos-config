#!/usr/bin/env bash
# Fuzzel menu for toggling Wi-Fi / Bluetooth or exiting airplane mode via rfkill.
set -u

state=$(rfkill --json 2>/dev/null) || exit 0
bt_blocked=$(printf '%s' "$state" | jq -r '[.rfkilldevices[] | select(.type == "bluetooth") | (.soft == "blocked" or .hard == "blocked")] | any')
wifi_blocked=$(printf '%s' "$state" | jq -r '[.rfkilldevices[] | select(.type == "wlan") | (.soft == "blocked" or .hard == "blocked")] | any')

bt_opt=$([ "$bt_blocked" = true ] && echo "Turn Bluetooth on" || echo "Turn Bluetooth off")
wifi_opt=$([ "$wifi_blocked" = true ] && echo "Turn Wi-Fi on" || echo "Turn Wi-Fi off")

choice=$(printf 'Exit airplane mode (unblock all)\n%s\n%s\n' "$bt_opt" "$wifi_opt" \
  | fuzzel --dmenu --prompt 'Radios: ') || exit 0

case "$choice" in
  "Exit airplane mode (unblock all)") rfkill unblock all ;;
  "Turn Bluetooth on") rfkill unblock bluetooth ;;
  "Turn Bluetooth off") rfkill block bluetooth ;;
  "Turn Wi-Fi on") rfkill unblock wifi ;;
  "Turn Wi-Fi off") rfkill block wifi ;;
esac
