#!/usr/bin/env bash
# Waybar audio block: one PipeWire snapshot supplies both device tooltips;
# one jq invocation formats all audio fields.
set -euo pipefail

devices="$(pw-dump)"
output="$(wpctl get-volume @DEFAULT_AUDIO_SINK@)" || output=""
input="$(wpctl get-volume @DEFAULT_AUDIO_SOURCE@)" || input=""

printf '%s\n' "$devices" | jq -c --arg output "$output" --arg input "$input" '
  def device_name($key):
    . as $devices |
    ([.[] | select(.type == "PipeWire:Interface:Metadata") |
      .metadata[]? | select(.key == $key) |
      (.value | if type == "string" then fromjson else . end).name][0]) as $name |
    ([$devices[] | .info.props? |
      select(.["node.name"] == $name and $name != null)][0]) as $node |
    if $node == null then "Unavailable" else
      ([$devices[] | select((.id | tostring) == ($node["device.id"] | tostring)) |
        .info.props?][0] // {}) as $device |
      [$node["node.description"], $node["node.nick"],
        $node["alsa.mixer_name"], $device["alsa.mixer_name"],
        $device["device.product.name"]] |
      map(select(. != null and . != "")) | unique |
      if length == 0 then $name else join("\n  ") end
    end;
  def volume($raw):
    if $raw == "" then "Unavailable" else
      ($raw | split(" ") | map(select(. != ""))) as $parts |
      "\(($parts[1] | tonumber) * 100 + 0.5 | floor)%"
      + (if $raw | contains("[MUTED]") then " (muted)" else "" end)
    end;
  volume($output) as $output_volume |
  volume($input) as $input_volume |
  (if $output | contains("[MUTED]") then "󰖁" else "󰕾" end) as $icon |
  {text: ($icon + " " + $output_volume),
   tooltip: (("Default output: " + device_name("default.audio.sink")
     + "\nVolume: " + $output_volume
     + "\n\nDefault input: " + device_name("default.audio.source")
     + "\nVolume: " + $input_volume) | @html)}
'
