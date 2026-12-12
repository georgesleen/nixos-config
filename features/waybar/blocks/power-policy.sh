#!/usr/bin/env bash
# Prints readable hardware power policy details (DMI, firmware profile, CPU EPP/turbo,
# PCIe ASPM, DRM GPU runtime power & mode) for the Waybar watts tooltip.
set -euo pipefail

show() {
  local label="$1" file="$2" value
  [ -r "$file" ] || return 0
  read -r value < "$file" || return 0
  printf '%s: %s\n' "$label" "$value"
}

show "Computer" /sys/class/dmi/id/product_name
show "Firmware platform profile" /sys/firmware/acpi/platform_profile

preferences=""
for file in /sys/devices/system/cpu/cpufreq/policy*/energy_performance_preference; do
  [ -r "$file" ] || continue
  read -r value < "$file" || continue
  preferences+="$value"$'\n'
done
if [ -n "$preferences" ]; then
  printf 'CPU EPP: %s\n' "$(printf '%s' "$preferences" | sort -u | paste -sd ', ' -)"
fi

if [ -r /sys/devices/system/cpu/intel_pstate/no_turbo ]; then
  read -r disabled < /sys/devices/system/cpu/intel_pstate/no_turbo
  if [ "$disabled" = 0 ]; then echo "CPU turbo: enabled"; else echo "CPU turbo: disabled"; fi
else
  show "CPU boost (1 = enabled)" /sys/devices/system/cpu/cpufreq/boost
fi

show "PCIe ASPM policy (active in brackets)" /sys/module/pcie_aspm/parameters/policy

for device in /sys/class/drm/card[0-9]*/device; do
  [ -d "$device" ] || continue
  card="${device%/device}"
  card="${card##*/}"
  [[ "$card" =~ ^card[0-9]+$ ]] || continue
  show "GPU $card runtime power control" "$device/power/control"
  show "GPU $card runtime status" "$device/power/runtime_status"
  show "GPU $card DPM policy" "$device/power_dpm_force_performance_level"
  for file in "$device"/tile*/gt*/freq*/power_profile; do
    show "GPU $card ${file#"$device"/} mode" "$file"
  done
done

show "Intel GPU power saving (i915 enable_dc)" /sys/module/i915/parameters/enable_dc
