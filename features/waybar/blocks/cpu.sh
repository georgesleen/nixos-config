#!/usr/bin/env bash
# Waybar CPU block: 1-minute load/cores, P/E/LP-E average frequencies, and temp.

cpu_in_list() {
  local cpu=$1 ranges=$2 range first last
  for range in ${ranges//,/ }; do
    first=${range%-*}
    last=${range#*-}
    [ "$cpu" -ge "$first" ] && [ "$cpu" -le "$last" ] && return 0
  done
  return 1
}

cpu_freq() {
  local sum=0 count=0 f val cpu group base name online
  local performance="" efficiency=""
  local -A group_count=() group_sum=()
  [ ! -r /sys/bus/event_source/devices/cpu_core/cpus ] ||
    read -r performance < /sys/bus/event_source/devices/cpu_core/cpus
  [ ! -r /sys/bus/event_source/devices/cpu_atom/cpus ] ||
    read -r efficiency < /sys/bus/event_source/devices/cpu_atom/cpus
  for f in /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq; do
    read -r val < "$f" 2>/dev/null || continue
    cpu=${f#/sys/devices/system/cpu/cpu}
    cpu=${cpu%%/*}
    if [ -r "/sys/devices/system/cpu/cpu$cpu/online" ]; then
      read -r online < "/sys/devices/system/cpu/cpu$cpu/online"
      [ "$online" != 0 ] || continue
    fi
    sum=$(( sum + val ))
    count=$(( count + 1 ))
    if cpu_in_list "$cpu" "$performance"; then group=P
    elif cpu_in_list "$cpu" "$efficiency"; then
      group=E
      # LP-E shares the Atom PMU; nominal base frequency survives turbo/driver switches.
      base=0
      read -r base < "${f%/*}/base_frequency" 2>/dev/null || base=0
      if [[ "$model" == *"Ultra X7 358H"* && "$base" == 1500000 ]]; then group=LP-E; fi
    else continue
    fi
    group_count[$group]=$(( ${group_count[$group]:-0} + 1 ))
    group_sum[$group]=$(( ${group_sum[$group]:-0} + val ))
  done
  freq=0
  [ "$count" -eq 0 ] || freq=$(( sum / count / 1000 ))
  coreTooltip=""
  for group in P E LP-E; do
    count=${group_count[$group]:-0}
    [ "$count" -gt 0 ] || continue
    case "$group" in
      P) name="Performance (P)" ;;
      E) name="Efficiency (E)" ;;
      LP-E) name="Low-power efficiency (LP-E)" ;;
    esac
    coreTooltip+=$'\n'"$name: $count logical CPUs, average $("$FMT_FREQ" "$(( group_sum[$group] / count / 1000 ))")"
  done
}

cpu_temp() {
  local d name f max=0 val
  for d in /sys/class/hwmon/hwmon*; do
    read -r name < "$d/name" 2>/dev/null || continue
    case "$name" in coretemp|k10temp|zenpower) ;; *) continue ;; esac
    for f in "$d"/temp*_input; do
      read -r val < "$f" 2>/dev/null || continue
      [ "$val" -gt "$max" ] && max="$val"
    done
  done
  [ "$max" -gt 0 ] && echo $(( max / 1000 )) || echo ""
}

read -r load _ < /proc/loadavg
cores=$(nproc)
model=""
while IFS=: read -r key value; do
  case "$key" in "model name"*) model="${value# }"; break ;; esac
done < /proc/cpuinfo
cpu_freq
temp=$(cpu_temp)

# Normalise load to 0-100 for colour thresholds.
pct=$(awk -v l="$load" -v c="$cores" 'BEGIN{printf "%d", (l/c)*100}')
if [ "${pct:-0}" -ge 80 ]; then color="$COLOR_LOAD_HIGH"
elif [ "${pct:-0}" -ge 50 ]; then color="$COLOR_LOAD"
else color="$COLOR_CPU"
fi

label="$load/${cores}c"
tooltip="CPU load (1 minute): $load / $cores logical CPUs"
[ -z "$model" ] || tooltip="CPU: $model"$'\n'"$tooltip"
tooltip+="$coreTooltip"
tooltip+=$'\n'"Average frequency: $("$FMT_FREQ" "$freq")"
[ -z "$temp" ] || tooltip+=$'\n'"CPU temperature (hottest core/package): $temp °C"
if [ "${1:-}" != compact ]; then
  [ "$freq" -gt 0 ] 2>/dev/null && label="$label @ $("$FMT_FREQ" "$freq")"
  [ -n "$temp" ] && label="$label (${temp} °C)"
fi

"$TOOLTIP_JSON" "<span color='$color'>󰍛 $label</span>" "$tooltip"
