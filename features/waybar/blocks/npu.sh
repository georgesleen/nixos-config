#!/usr/bin/env bash
# Waybar NPU block: intel_vpu busy-time counter (hidden without an NPU).

device=/sys/class/accel/accel0/device
[ -r "$device/npu_busy_time_us" ] || exit 0

STATE="${XDG_RUNTIME_DIR:-/tmp}/waybar-npu-state-${1:-full}"
read -r busy_us < "$device/npu_busy_time_us"
now=${EPOCHREALTIME//[!0-9]/}
idle=$(( now - busy_us ))
busy=0
if [ -f "$STATE" ]; then
  read -r prev_time prev_idle < "$STATE" 2>/dev/null || true
  busy=$("$GPU_BUSY" "${prev_time:-}" "${prev_idle:-}" "$now" "$idle")
fi
printf '%s %s\n' "$now" "$idle" > "$STATE"

freq=0 max=0 memory=0 status=unknown
read -r freq < "$device/npu_current_frequency_mhz" 2>/dev/null || true
read -r max < "$device/npu_max_frequency_mhz" 2>/dev/null || true
read -r memory < "$device/npu_memory_utilization" 2>/dev/null || true
read -r status < "$device/power/runtime_status" 2>/dev/null || true

if [ "$busy" -ge 80 ]; then color="$COLOR_LOAD_HIGH"
elif [ "$busy" -ge 50 ]; then color="$COLOR_LOAD"
else color="$COLOR_GPU"
fi

label="$busy%"
tooltip="NPU busy: $busy%"
tooltip+=$'\n'"NPU frequency: $("$FMT_FREQ" "$freq") of $("$FMT_FREQ" "$max")"
tooltip+=$'\n'"NPU memory: $("$FMT_BYTES" "$memory")"
tooltip+=$'\n'"NPU runtime power: $status"
if [ "${1:-}" != compact ] && [ "$freq" -gt 0 ] 2>/dev/null; then
  label="$label @ $("$FMT_FREQ" "$freq")"
fi

"$TOOLTIP_JSON" "<span color='$color'>󰘚 $label</span>" "$tooltip"
