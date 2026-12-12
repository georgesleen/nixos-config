#!/usr/bin/env bash
# Waybar brightness block: backlight percentage + backlight/keyboard/ambient lux tooltip.
set -euo pipefail

cur="$(brightnessctl --class=backlight get)"
max="$(brightnessctl --class=backlight max)"
tooltip="Backlight: $cur / $max ($((cur * 100 / max))%)"

for device in /sys/class/backlight/*; do
  [ -r "$device/brightness" ] || continue
  tooltip+=$'\n'"Backlight device: ${device##*/}"
done
for device in /sys/class/leds/*::kbd_backlight; do
  [ -r "$device/brightness" ] && [ -r "$device/max_brightness" ] || continue
  read -r level < "$device/brightness"
  read -r maximum < "$device/max_brightness"
  tooltip+=$'\n'"Keyboard (${device##*/}): $level / $maximum"
done
for device in /sys/bus/iio/devices/iio:device*; do
  if [ -r "$device/in_illuminance_input" ]; then
    read -r lux < "$device/in_illuminance_input"
  elif [ -r "$device/in_illuminance_raw" ] && [ -r "$device/in_illuminance_scale" ]; then
    read -r raw < "$device/in_illuminance_raw"
    read -r scale < "$device/in_illuminance_scale"
    offset=0
    [ ! -r "$device/in_illuminance_offset" ] || read -r offset < "$device/in_illuminance_offset"
    lux=$(awk -v raw="$raw" -v scale="$scale" -v offset="$offset" \
      'BEGIN { printf "%.1f", (raw + offset) * scale }')
  else
    continue
  fi
  tooltip+=$'\n'"Ambient light: $lux lux"
done

"$TOOLTIP_JSON" "<span color='$COLOR_BRIGHTNESS'>󰃟 $((cur * 100 / max))%</span>" "$tooltip"
