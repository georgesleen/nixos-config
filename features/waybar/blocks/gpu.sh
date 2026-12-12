#!/usr/bin/env bash
# Waybar GPU block: render-GT idle residency (i915 RC6 or xe gtidle) + freq + model.

STATE="${XDG_RUNTIME_DIR:-/tmp}/waybar-gpu-state-${1:-full}"
MODEL_CACHE="${XDG_RUNTIME_DIR:-/tmp}/waybar-gpu-model"

rc6_path="" freq_path=""
for f in /sys/class/drm/card*/gt/gt0/rc6_residency_ms /sys/class/drm/card*/device/tile0/gt0/gtidle/idle_residency_ms; do
  [ -f "$f" ] && { rc6_path="$f"; break; }
done
for f in /sys/class/drm/card*/gt/gt0/rps_act_freq_mhz /sys/class/drm/card*/device/tile0/gt0/freq0/act_freq; do
  [ -f "$f" ] && { freq_path="$f"; break; }
done

# The model is fixed for the session, so lspci runs once per login.
gpu_model=""
if [ -f "$MODEL_CACHE" ]; then
  read -r gpu_model < "$MODEL_CACHE"
elif [ -n "$rc6_path" ]; then
  card_path="${rc6_path#/sys/class/drm/}"
  pci_device=$(readlink -f "/sys/class/drm/${card_path%%/*}/device")
  if [[ "${pci_device##*/}" =~ ^[[:xdigit:]]{4}:[[:xdigit:]]{2}:[[:xdigit:]]{2}\.[0-7]$ ]]; then
    gpu_model=$(lspci -D -s "${pci_device##*/}" | awk '{sub(/^[^ ]+ [^:]+: /, ""); print}')
    [ -z "$gpu_model" ] || printf '%s\n' "$gpu_model" > "$MODEL_CACHE"
  fi
fi

# Intel: GPU busy = 1 - (Δrc6_ms / Δwall_ms)
intel_busy() {
  local now rc6 busy prev_time prev_rc6
  read -r rc6 < "$rc6_path"
  now=${EPOCHREALTIME//[!0-9]/}
  now=$(( now / 1000 ))
  busy=0
  if [ -f "$STATE" ]; then
    read -r prev_time prev_rc6 < "$STATE" 2>/dev/null || true
    busy=$("$GPU_BUSY" "${prev_time:-}" "${prev_rc6:-}" "$now" "$rc6")
  fi
  printf '%s %s\n' "$now" "$rc6" > "$STATE"
  echo "$busy"
}

intel_freq() {
  local value=0
  [ -f "$freq_path" ] && read -r value < "$freq_path"
  echo "$value"
}

intel_temp() {
  local d name value
  for d in /sys/class/hwmon/hwmon*; do
    read -r name < "$d/name" 2>/dev/null || continue
    [ "$name" = "coretemp" ] || continue
    read -r value < "$d/temp1_input" 2>/dev/null && echo $(( value / 1000 )) && return
  done
  echo ""
}

busy=0 freq=0 temp=""
if [ -f "$rc6_path" ]; then
  busy=$(intel_busy); freq=$(intel_freq); temp=$(intel_temp)
else
  "$TOOLTIP_JSON" "<span color='$COLOR_MUTED'>󰾲 GPU n/a</span>" "GPU utilization unavailable"
  exit 0
fi

if [ "${busy:-0}" -ge 80 ]; then color="$COLOR_LOAD_HIGH"
elif [ "${busy:-0}" -ge 50 ]; then color="$COLOR_LOAD"
else color="$COLOR_GPU"
fi

label="${busy}%"
tooltip="Render GPU busy: $busy%"
[ -z "$gpu_model" ] || tooltip="GPU: $gpu_model"$'\n'"$tooltip"
tooltip+=$'\n'"Render GPU frequency: $("$FMT_FREQ" "${freq:-0}")"
for media_freq in /sys/class/drm/card*/device/tile0/gt1/freq0/act_freq; do
  [ -r "$media_freq" ] || continue
  read -r media < "$media_freq"
  tooltip+=$'\n'"Media GT frequency: $("$FMT_FREQ" "$media")"
done
[ -z "$temp" ] || tooltip+=$'\n'"CPU package temperature (shared package): $temp °C"
if [ "${1:-}" != compact ]; then
  [ "${freq:-0}" -gt 0 ] 2>/dev/null && label="$label @ $("$FMT_FREQ" "${freq:-0}")"
  [ -n "$temp" ] && label="$label (${temp} °C)"
fi

"$TOOLTIP_JSON" "<span color='$color'>󰾲 $label</span>" "$tooltip"
