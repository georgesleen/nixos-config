#!/bin/sh
# Normalizes `busctl --json=short call org.freedesktop.UPower <dev>
# org.freedesktop.DBus.Properties GetAll s org.freedesktop.UPower.Device`
# output on stdin into a flat JSON object with UPower state names.
#
# JQ overrides the jq binary.

"${JQ:-jq}" -c '
  ["unknown","charging","discharging","empty","fully-charged","pending-charge","pending-discharge"] as $states
  | (.data[0] // {}) as $p
  | {
      vendor: ($p.Vendor.data // ""),
      model: ($p.Model.data // ""),
      native_path: ($p.NativePath.data // ""),
      state: ($states[$p.State.data // 0] // "unknown"),
      percentage: (($p.Percentage.data // 0) | round),
      energy: ($p.Energy.data // 0),
      energy_full: ($p.EnergyFull.data // 0),
      energy_full_design: ($p.EnergyFullDesign.data // 0),
      energy_rate: ($p.EnergyRate.data // 0),
      capacity: ($p.Capacity.data // 0),
      time_to_empty: ($p.TimeToEmpty.data // 0),
      time_to_full: ($p.TimeToFull.data // 0)
    }
'
