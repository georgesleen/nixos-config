#!/bin/sh
# Formats `rfkill --json` on stdin into one Waybar JSON line.
#
# Hidden (empty text) whenever Wi-Fi is unblocked (or absent), so turning off
# Bluetooth alone never claims airplane mode. When Wi-Fi is soft- or hard-
# blocked, shows `󰀝` if Bluetooth is also blocked (or absent), or `󰀝 󰂯` if
# Bluetooth has been re-enabled inside airplane mode.
#
# COLOR sets the Pango span colour (optional). JQ overrides the jq binary.

"${JQ:-jq}" -c --arg color "${COLOR-}" '
  (.rfkilldevices // []) as $devs
  | def blocked: (.soft == "blocked") or (.hard == "blocked");
    def reason:
      if .hard == "blocked" and .soft == "blocked" then "blocked (hard+soft)"
      elif .hard == "blocked" then "blocked (hard)"
      elif .soft == "blocked" then "blocked (soft)"
      else "on" end;
    def span($t): if $color != "" then "<span color=\"\($color)\">\($t)</span>" else $t end;
  [ $devs[] | select(.type == "wlan") ] as $wlan
  | [ $devs[] | select(.type == "bluetooth") ] as $bt
  | if ($wlan | length) == 0 or ($wlan | all(blocked | not)) then
      {text: "", tooltip: ""}
    else
      ($bt | length > 0 and any(blocked | not)) as $bt_on
      | {
          text: span(if $bt_on then "󰀝 󰂯" else "󰀝" end),
          tooltip: (
            [
              (if $bt_on then "Airplane mode (Bluetooth on)" else "Airplane mode" end),
              ($wlan[] | "Wi-Fi (\(.device)): \(reason)"),
              ($bt[] | "Bluetooth (\(.device)): \(reason)"),
              "Click to manage radios"
            ] | join("\n")
          )
        }
    end
'
