# Status bar. See NOTES.md.

{
  lib,
  osConfig,
  pkgs,
  ...
}:

let
  thresh = import ../battery/battery-thresholds.nix;

  statusStyle = import ./status-style.nix;
  c = statusStyle.palette;

  # GTK CSS wants decimal rgba(); the palette stores hex, so a theme never has
  # to write a colour twice in two notations.
  hexToRgba =
    hex: alpha:
    let
      h = lib.toLower (lib.removePrefix "#" hex);
      nibble = ch: lib.stringLength (lib.head (lib.splitString ch "0123456789abcdef"));
      byte =
        i: toString (16 * nibble (lib.substring (2 * i) 1 h) + nibble (lib.substring (2 * i + 1) 1 h));
    in
    "rgba(${byte 0}, ${byte 1}, ${byte 2}, ${alpha})";
  # Pure formatting (GHz/MHz, binary GiB/TiB, hours to h/m) lives in waybar-fmt.sh
  # so the rounding and unit boundaries are testable; run by `make test`.
  waybarFmt = pkgs.writeShellScript "waybar-fmt" ''
    PATH="${pkgs.gawk}/bin:$PATH"
    ${builtins.readFile ./waybar-fmt.sh}
  '';
  # RC6 residency delta maths, split out so the clamps and the counter-reset
  # case are testable; run by `make test`.
  gpuBusy = pkgs.writeShellScript "gpu-busy" (builtins.readFile ./gpu-busy.sh);
  fmtFreq = pkgs.writeShellScript "fmt-freq" ''exec ${waybarFmt} freq "$@"'';
  fmtBytes = pkgs.writeShellScript "fmt-bytes" ''exec ${waybarFmt} bytes "$@"'';

  tooltipJson = pkgs.writeShellScript "waybar-tooltip-json" ''
    exec ${pkgs.jq}/bin/jq -n -c --arg text "$1" --arg tooltip "$2" \
      '{text: $text, tooltip: ($tooltip | @html)}'
  '';

  brightnessBlock = pkgs.writeShellScript "waybar-brightness" ''
    set -euo pipefail
    cur="$(${pkgs.brightnessctl}/bin/brightnessctl --class=backlight get)"
    max="$(${pkgs.brightnessctl}/bin/brightnessctl --class=backlight max)"
    tooltip="Backlight: $cur / $max ($((cur * 100 / max))%)"
    for device in /sys/class/backlight/*; do
      [ -r "$device/brightness" ] || continue
      tooltip+=$'\n'"Backlight device: ''${device##*/}"
    done
    for device in /sys/class/leds/*::kbd_backlight; do
      [ -r "$device/brightness" ] && [ -r "$device/max_brightness" ] || continue
      read -r level < "$device/brightness"
      read -r maximum < "$device/max_brightness"
      tooltip+=$'\n'"Keyboard (''${device##*/}): $level / $maximum"
    done
    for device in /sys/bus/iio/devices/iio:device*; do
      if [ -r "$device/in_illuminance_input" ]; then
        read -r lux < "$device/in_illuminance_input"
      elif [ -r "$device/in_illuminance_raw" ] && [ -r "$device/in_illuminance_scale" ]; then
        read -r raw < "$device/in_illuminance_raw"
        read -r scale < "$device/in_illuminance_scale"
        offset=0
        [ ! -r "$device/in_illuminance_offset" ] || read -r offset < "$device/in_illuminance_offset"
        lux=$(${pkgs.gawk}/bin/awk -v raw="$raw" -v scale="$scale" -v offset="$offset" \
          'BEGIN { printf "%.1f", (raw + offset) * scale }')
      else
        continue
      fi
      tooltip+=$'\n'"Ambient light: $lux lux"
    done
    ${tooltipJson} "<span color='${c.brightness}'>󰃟 $((cur * 100 / max))%</span>" "$tooltip"
  '';
  # One PipeWire snapshot supplies both device tooltips; one jq formats all audio fields.
  audioBlock = pkgs.writeShellScript "waybar-audio" ''
    set -euo pipefail
    devices="$(${pkgs.pipewire}/bin/pw-dump)"
    output="$(${pkgs.wireplumber}/bin/wpctl get-volume @DEFAULT_AUDIO_SINK@)" || output=""
    input="$(${pkgs.wireplumber}/bin/wpctl get-volume @DEFAULT_AUDIO_SOURCE@)" || input=""
    printf '%s\n' "$devices" | ${pkgs.jq}/bin/jq -c --arg output "$output" --arg input "$input" '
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
  '';
  powerPolicyDetails = pkgs.writeShellScript "waybar-power-policy-details" ''
    set -euo pipefail
    PATH="${pkgs.coreutils}/bin:${pkgs.gawk}/bin:$PATH"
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
      card="''${device%/device}"
      card="''${card##*/}"
      [[ "$card" =~ ^card[0-9]+$ ]] || continue
      show "GPU $card runtime power control" "$device/power/control"
      show "GPU $card runtime status" "$device/power/runtime_status"
      show "GPU $card DPM policy" "$device/power_dpm_force_performance_level"
      for file in "$device"/tile*/gt*/freq*/power_profile; do
        show "GPU $card ''${file#"$device"/} mode" "$file"
      done
    done
    show "Intel GPU power saving (i915 enable_dc)" /sys/module/i915/parameters/enable_dc
  '';
  # Queries UPower over D-Bus via single-threaded busctl instead of the upower
  # CLI, whose GLib/gdbus worker thread races with exit() and aborts on heap
  # teardown (see NOTES.md).
  upowerParse = pkgs.writeShellScript "upower-parse" ''
    export JQ="${pkgs.jq}/bin/jq"
    ${builtins.readFile ../battery/upower-parse.sh}
  '';
  upowerBattery = pkgs.writeShellScript "upower-battery" ''
    set -euo pipefail
    busctl="${pkgs.systemd}/bin/busctl"
    jq="${pkgs.jq}/bin/jq"
    bat=$("$busctl" --json=short call org.freedesktop.UPower /org/freedesktop/UPower \
      org.freedesktop.UPower EnumerateDevices 2>/dev/null \
      | "$jq" -r '.data[0][] | select(test("battery|BAT"; "i"))' | ${pkgs.coreutils}/bin/head -n 1)
    [ -n "$bat" ] || exit 0
    "$busctl" --json=short call org.freedesktop.UPower "$bat" \
      org.freedesktop.DBus.Properties GetAll s org.freedesktop.UPower.Device 2>/dev/null \
      | ${upowerParse}
  '';
  powerBlock = pkgs.writeShellScript "waybar-power" ''
    set -euo pipefail
    PATH="${pkgs.gawk}/bin:$PATH"
    jq="${pkgs.jq}/bin/jq"
    tooltip="Battery power: unavailable"
    text="<span color='${c.muted}'>󱐋 n/a</span>"
    data="$(${upowerBattery})"
    if [ -n "$data" ]; then
      IFS=$'\t' read -r state rate_num < <(printf '%s\n' "$data" | "$jq" -r '[.state, .energy_rate] | @tsv')
      rate=$(awk -v r="$rate_num" 'BEGIN{printf "%.2f W", r}')
      text="<span color='${c.power}'>󱐋 $rate</span>"
      tooltip="Battery state: $state"$'\n'"Battery energy rate: $rate (not wall power)"
    fi
    policy="$(${powerPolicyDetails})"
    [ -z "$policy" ] || tooltip+=$'\n\n'"$policy"
    ${tooltipJson} "$text" "$tooltip"
  '';
  batteryBlock = pkgs.writeShellScript "waybar-battery" ''
    set -euo pipefail
    PATH="${pkgs.gawk}/bin:$PATH"
    jq="${pkgs.jq}/bin/jq"
    data="$(${upowerBattery})"
    if [ -z "$data" ]; then
      ${tooltipJson} "<span color='${c.muted}'>󰂑 n/a</span>" "Battery: unavailable"
      exit 0
    fi
    IFS=$'\t' read -r vendor model native_path state pct_num energy energy_full energy_full_design rate capacity tte_sec ttf_sec < <(
      printf '%s\n' "$data" | "$jq" -r '[
        .vendor, .model, .native_path, .state, .percentage,
        .energy, .energy_full, .energy_full_design, .energy_rate,
        .capacity, .time_to_empty, .time_to_full
      ] | @tsv'
    )
    pct="''${pct_num}%"
    fmt_time() { ${waybarFmt} time "$1"; }
    tte_hours=""
    ttf_hours=""
    if [ -n "$rate" ] && awk -v r="$rate" 'BEGIN{exit (r>0.1)?0:1}'; then
      # Count down to the hibernate target (criticalPct), not 0%.
      if [ -n "$energy" ] && [ -n "$energy_full" ]; then
        tte_hours="$(awk -v e="$energy" -v ef="$energy_full" -v r="$rate" -v c=${toString thresh.criticalPct} \
          'BEGIN{u=e-ef*c/100; if(u<0)u=0; printf "%.2f", u/r}')"
      fi
      if [ -n "$energy_full" ] && [ -n "$energy" ]; then
        ttf_hours="$(awk -v ef="$energy_full" -v e="$energy" -v r="$rate" 'BEGIN{printf "%.2f", (ef-e)/r}')"
      fi
    fi
    tte_fmt="$(fmt_time "$tte_hours")"
    ttf_fmt="$(fmt_time "$ttf_hours")"
    # Icon tracks charge level; colour tracks whether anything is wrong, which
    # is a coarser split (charging, <20%, <10%), so the two do not line up.
    if [ "$state" = "charging" ]; then
      icon="󰂄"
      color="${c.batCharge}"
      label="$pct (chg) $ttf_fmt"
    elif [ "$state" = "fully-charged" ]; then
      icon="󰁹"
      color="${c.battery}"
      label="$pct (full)"
    elif [ "$pct_num" -le 15 ]; then
      icon="󰁺"
      color=$([ "$pct_num" -lt 10 ] && echo "${c.batCrit}" || echo "${c.batLow}")
      label="$pct $tte_fmt"
    elif [ "$pct_num" -le 30 ]; then
      icon="󰁼"
      color=$([ "$pct_num" -lt 20 ] && echo "${c.batLow}" || echo "${c.battery}")
      label="$pct $tte_fmt"
    elif [ "$pct_num" -le 60 ]; then
      icon="󰁾"
      color="${c.battery}"
      label="$pct $tte_fmt"
    else
      icon="󰂁"
      color="${c.battery}"
      label="$pct $tte_fmt"
    fi
    tooltip=""
    [ -z "$native_path" ] || tooltip+="native-path: $native_path"$'\n'
    [ -z "$vendor" ] || tooltip+="vendor: $vendor"$'\n'
    [ -z "$model" ] || tooltip+="model: $model"$'\n'
    tooltip+="state: $state"$'\n'
    tooltip+="percentage: $pct"$'\n'
    tooltip+="$(awk -v e="$energy" -v ef="$energy_full" -v ed="$energy_full_design" -v r="$rate" -v cap="$capacity" '
      BEGIN {
        printf "energy: %.2f Wh\nenergy-full: %.2f Wh\nenergy-full-design: %.2f Wh\nenergy-rate: %.2f W\nHealth (full/design): %.1f%%", e, ef, ed, r, cap
      }')"
    if [ "$tte_sec" -gt 0 ] 2>/dev/null; then
      upower_tte="$(fmt_time "$(awk -v s="$tte_sec" 'BEGIN{printf "%.2f", s/3600}')")"
      tooltip+=$'\n'"time to empty: $upower_tte"
    fi
    if [ "$ttf_sec" -gt 0 ] 2>/dev/null; then
      upower_ttf="$(fmt_time "$(awk -v s="$ttf_sec" 'BEGIN{printf "%.2f", s/3600}')")"
      tooltip+=$'\n'"time to full: $upower_ttf"
    fi
    if [ "$state" = discharging ]; then
      tooltip+=$'\n'"Discharge countdown: $tte_fmt to ${toString thresh.criticalPct}% hibernate target"
    fi
    for device in /sys/class/power_supply/*; do
      [ -r "$device/type" ] || continue
      read -r type < "$device/type"
      [ "$type" = Battery ] || continue
      for field in cycle_count charge_control_start_threshold charge_control_end_threshold; do
        [ -r "$device/$field" ] || continue
        read -r value < "$device/$field" || continue
        tooltip+=$'\n'"''${device##*/} $field: $value"
      done
    done
    ${tooltipJson} "<span color='$color'>$icon $label</span>" "$tooltip"
  '';
  cpuBlock = pkgs.writeShellScript "waybar-cpu" ''
    cpu_in_list() {
      local cpu=$1 ranges=$2 range first last
      for range in ''${ranges//,/ }; do
        first=''${range%-*}
        last=''${range#*-}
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
        cpu=''${f#/sys/devices/system/cpu/cpu}
        cpu=''${cpu%%/*}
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
          read -r base < "''${f%/*}/base_frequency" 2>/dev/null || base=0
          if [[ "$model" == *"Ultra X7 358H"* && "$base" == 1500000 ]]; then group=LP-E; fi
        else continue
        fi
        group_count[$group]=$(( ''${group_count[$group]:-0} + 1 ))
        group_sum[$group]=$(( ''${group_sum[$group]:-0} + val ))
      done
      freq=0
      [ "$count" -eq 0 ] || freq=$(( sum / count / 1000 ))
      coreTooltip=""
      for group in P E LP-E; do
        count=''${group_count[$group]:-0}
        [ "$count" -gt 0 ] || continue
        case "$group" in
          P) name="Performance (P)" ;;
          E) name="Efficiency (E)" ;;
          LP-E) name="Low-power efficiency (LP-E)" ;;
        esac
        coreTooltip+=$'\n'"$name: $count logical CPUs, average $(${fmtFreq} "$(( group_sum[$group] / count / 1000 ))")"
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
    cores=$(${pkgs.coreutils}/bin/nproc)
    model=""
    while IFS=: read -r key value; do
      case "$key" in "model name"*) model="''${value# }"; break ;; esac
    done < /proc/cpuinfo
    cpu_freq
    temp=$(cpu_temp)

    # Normalise load to 0-100 for colour thresholds
    pct=$(awk -v l="$load" -v c="$cores" 'BEGIN{printf "%d", (l/c)*100}')
    if [ "''${pct:-0}" -ge 80 ]; then color="${c.loadHigh}"
    elif [ "''${pct:-0}" -ge 50 ]; then color="${c.load}"
    else color="${c.cpu}"
    fi

    label="$load/''${cores}c"
    tooltip="CPU load (1 minute): $load / $cores logical CPUs"
    [ -z "$model" ] || tooltip="CPU: $model"$'\n'"$tooltip"
    tooltip+="$coreTooltip"
    tooltip+=$'\n'"Average frequency: $(${fmtFreq} "$freq")"
    [ -z "$temp" ] || tooltip+=$'\n'"CPU temperature (hottest core/package): $temp °C"
    if [ "''${1:-}" != compact ]; then
      [ "$freq" -gt 0 ] 2>/dev/null && label="$label @ $(${fmtFreq} "$freq")"
      [ -n "$temp" ] && label="$label (''${temp} °C)"
    fi
    ${tooltipJson} "<span color='$color'>󰍛 $label</span>" "$tooltip"
  '';
  gpuBlock = pkgs.writeShellScript "waybar-gpu" ''
    STATE="''${XDG_RUNTIME_DIR:-/tmp}/waybar-gpu-state-''${1:-full}"
    MODEL_CACHE="''${XDG_RUNTIME_DIR:-/tmp}/waybar-gpu-model"
    # Render-GT idle residency and actual frequency: i915 paths, then xe.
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
      card_path="''${rc6_path#/sys/class/drm/}"
      pci_device=$(${pkgs.coreutils}/bin/readlink -f "/sys/class/drm/''${card_path%%/*}/device")
      if [[ "''${pci_device##*/}" =~ ^[[:xdigit:]]{4}:[[:xdigit:]]{2}:[[:xdigit:]]{2}\.[0-7]$ ]]; then
        gpu_model=$(${pkgs.pciutils}/bin/lspci -D -s "''${pci_device##*/}" |
          ${pkgs.gawk}/bin/awk '{sub(/^[^ ]+ [^:]+: /, ""); print}')
        [ -z "$gpu_model" ] || printf '%s\n' "$gpu_model" > "$MODEL_CACHE"
      fi
    fi

    # Intel: GPU busy = 1 - (Δrc6_ms / Δwall_ms)
    intel_busy() {
      local now rc6 busy prev_time prev_rc6
      read -r rc6 < "$rc6_path"
      now=''${EPOCHREALTIME//[!0-9]/}
      now=$(( now / 1000 ))
      busy=0
      if [ -f "$STATE" ]; then
        read -r prev_time prev_rc6 < "$STATE" 2>/dev/null || true
        busy=$(${gpuBusy} "''${prev_time:-}" "''${prev_rc6:-}" "$now" "$rc6")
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
      ${tooltipJson} "<span color='${c.muted}'>󰾲 GPU n/a</span>" "GPU utilization unavailable"
      exit 0
    fi

    if [ "''${busy:-0}" -ge 80 ]; then color="${c.loadHigh}"
    elif [ "''${busy:-0}" -ge 50 ]; then color="${c.load}"
    else color="${c.gpu}"
    fi

    label="''${busy}%"
    tooltip="Render GPU busy: $busy%"
    [ -z "$gpu_model" ] || tooltip="GPU: $gpu_model"$'\n'"$tooltip"
    tooltip+=$'\n'"Render GPU frequency: $(${fmtFreq} "''${freq:-0}")"
    for media_freq in /sys/class/drm/card*/device/tile0/gt1/freq0/act_freq; do
      [ -r "$media_freq" ] || continue
      read -r media < "$media_freq"
      tooltip+=$'\n'"Media GT frequency: $(${fmtFreq} "$media")"
    done
    [ -z "$temp" ] || tooltip+=$'\n'"CPU package temperature (shared package): $temp °C"
    if [ "''${1:-}" != compact ]; then
      [ "''${freq:-0}" -gt 0 ] 2>/dev/null && label="$label @ $(${fmtFreq} "''${freq:-0}")"
      [ -n "$temp" ] && label="$label (''${temp} °C)"
    fi
    ${tooltipJson} "<span color='$color'>󰾲 $label</span>" "$tooltip"
  '';

  # NPU busy from the driver's busy-time counter; gpu-busy.sh takes the idle
  # time, which is wall time minus busy time.
  npuBlock = pkgs.writeShellScript "waybar-npu" ''
    device=/sys/class/accel/accel0/device
    [ -r "$device/npu_busy_time_us" ] || exit 0
    STATE="''${XDG_RUNTIME_DIR:-/tmp}/waybar-npu-state-''${1:-full}"
    read -r busy_us < "$device/npu_busy_time_us"
    now=''${EPOCHREALTIME//[!0-9]/}
    idle=$(( now - busy_us ))
    busy=0
    if [ -f "$STATE" ]; then
      read -r prev_time prev_idle < "$STATE" 2>/dev/null || true
      busy=$(${gpuBusy} "''${prev_time:-}" "''${prev_idle:-}" "$now" "$idle")
    fi
    printf '%s %s\n' "$now" "$idle" > "$STATE"
    freq=0 max=0 memory=0 status=unknown
    read -r freq < "$device/npu_current_frequency_mhz" 2>/dev/null || true
    read -r max < "$device/npu_max_frequency_mhz" 2>/dev/null || true
    read -r memory < "$device/npu_memory_utilization" 2>/dev/null || true
    read -r status < "$device/power/runtime_status" 2>/dev/null || true

    if [ "$busy" -ge 80 ]; then color="${c.loadHigh}"
    elif [ "$busy" -ge 50 ]; then color="${c.load}"
    else color="${c.gpu}"
    fi

    label="$busy%"
    tooltip="NPU busy: $busy%"
    tooltip+=$'\n'"NPU frequency: $(${fmtFreq} "$freq") of $(${fmtFreq} "$max")"
    tooltip+=$'\n'"NPU memory: $(${fmtBytes} "$memory")"
    tooltip+=$'\n'"NPU runtime power: $status"
    if [ "''${1:-}" != compact ] && [ "$freq" -gt 0 ] 2>/dev/null; then
      label="$label @ $(${fmtFreq} "$freq")"
    fi
    ${tooltipJson} "<span color='$color'>󰘚 $label</span>" "$tooltip"
  '';

  # Workspace strip for this bar's output (see workspace-strip.sh), redrawn on
  # every sway workspace event and on the tick the rename bindings send.
  workspaceStrip = pkgs.writeShellScript "workspace-strip" ''
    export JQ="${pkgs.jq}/bin/jq"
    ${builtins.readFile ./workspace-strip.sh}
  '';
  workspacesBlock = pkgs.writeShellScript "waybar-workspaces" ''
    state="''${XDG_STATE_HOME:-$HOME/.local/state}/sway-groups"
    export OUTPUT="''${WAYBAR_OUTPUT_NAME-}" GROUP_NAMES="$state/names" WS_LABELS="$state/workspaces"
    export FG="${c.fg}" MUTED="${c.muted}" ACCENT="${c.accent}" URGENT="${c.urgent}"
    show() { ${pkgs.sway}/bin/swaymsg -t get_workspaces | ${workspaceStrip}; }
    show
    ${pkgs.sway}/bin/swaymsg -r -t subscribe -m '["workspace","tick"]' | while read -r _; do show; done
  '';
  # RAM and swap used/available in one block and hover.
  memoryBlock = pkgs.writeShellScript "waybar-memory" ''
    set -euo pipefail
    total=0 available=0 swap_total=0 swap_available=0
    while read -r key value unit; do
      case "$key" in
        MemTotal:) total=$((value * 1024)) ;;
        MemAvailable:) available=$((value * 1024)) ;;
        SwapTotal:) swap_total=$((value * 1024)) ;;
        SwapFree:) swap_available=$((value * 1024)) ;;
      esac
    done < /proc/meminfo
    used=$((total - available))
    swap_used=$((swap_total - swap_available))
    percentage=$((100 * used / total))
    swap_percentage=0
    if [ "$swap_total" -gt 0 ]; then
      swap_percentage=$((100 * swap_used / swap_total))
    fi
    label="$(${fmtBytes} "$used" "$total")"
    swap_label="$(${fmtBytes} "$swap_used" "$swap_total")"
    available_label="$(${fmtBytes} "$available")"
    swap_available_label="$(${fmtBytes} "$swap_available")"
    tooltip="RAM used: $label ($percentage%)"
    tooltip+=$'\n'"Available: $available_label"
    tooltip+=$'\n'"Swap used: $swap_label ($swap_percentage%)"
    tooltip+=$'\n'"Swap available: $swap_available_label"
    ${tooltipJson} "󰒋 $label" "$tooltip"
  '';
  diskBlock = pkgs.writeShellScript "waybar-disk" ''
    set -euo pipefail
    PATH="${pkgs.gawk}/bin:$PATH"
    # Exclude virtual FUSE mounts and tolerate partial df failures so a stale mount does not hide the pill.
    filesystems="$((${pkgs.coreutils}/bin/df -B1 -l \
      -x tmpfs -x devtmpfs -x efivarfs -x squashfs -x overlay \
      -x fuse.gvfsd-fuse -x fuse.portal \
      --output=source,used,size,avail 2>/dev/null || true) \
      | awk 'NR>1 && $2 ~ /^[0-9]+$/ && $3 ~ /^[0-9]+$/ && $4 ~ /^[0-9]+$/ && $3 > 0 && !seen[$1]++ {print}')"
    read -r used_b total_b < <(printf '%s\n' "$filesystems" \
      | awk '{u+=$2; t+=$3} END{printf "%.0f %.0f\n", u, t}')
    label="$(${fmtBytes} "$used_b" "$total_b")"
    tooltip="Mounted filesystems"
    while read -r source used total available; do
      [ -n "$source" ] || continue
      details="$(${fmtBytes} "$used" "$total")"
      free="$(${fmtBytes} "$available")"
      tooltip+=$'\n'"$source: $details used/total; $free available"
      block_source="''${source%%\[*}"
      if [ -b "$block_source" ]; then
        models="$(${pkgs.util-linux}/bin/lsblk --json --inverse --paths --output NAME,MODEL "$block_source" |
          ${pkgs.jq}/bin/jq -r '[.blockdevices[] | recurse(.children[]?) |
            .model // empty | gsub("^\\s+|\\s+$"; "") |
            select(. != "")] | unique | join(", ")')"
        [ -z "$models" ] || tooltip+=$'\n'"Storage model: $models"
      fi
    done <<< "$filesystems"
    ${tooltipJson} "<span color='${c.disk}'>󰋊 $label</span>" "$tooltip"
  '';
  swayncClient = "${pkgs.swaynotificationcenter}/bin/swaync-client";
  airplaneFmt = pkgs.writeShellScript "waybar-airplane-fmt" ''
    export JQ="${pkgs.jq}/bin/jq" COLOR="${c.fg}"
    ${builtins.readFile ./airplane.sh}
  '';
  # Event-driven airplane-mode pill: hidden when Wi-Fi is unblocked, shows 󰀝
  # (or 󰀝 󰂯 if Bluetooth is re-enabled inside airplane mode) on rfkill events.
  airplaneBlock = pkgs.writeShellScript "waybar-airplane" ''
    rfkill="${pkgs.util-linux}/bin/rfkill"
    draw() { "$rfkill" --json 2>/dev/null | ${airplaneFmt}; }
    ${pkgs.coreutils}/bin/stdbuf -oL "$rfkill" event 2>/dev/null | while IFS= read -r _; do
      while IFS= read -r -t 0.05 _; do :; done
      draw
    done
  '';
  airplaneMenu = pkgs.writeShellScript "waybar-airplane-menu" ''
    set -u
    rfkill="${pkgs.util-linux}/bin/rfkill"
    jq="${pkgs.jq}/bin/jq"
    state=$("$rfkill" --json 2>/dev/null) || exit 0
    bt_blocked=$(printf '%s' "$state" | "$jq" -r '[.rfkilldevices[] | select(.type == "bluetooth") | (.soft == "blocked" or .hard == "blocked")] | any')
    wifi_blocked=$(printf '%s' "$state" | "$jq" -r '[.rfkilldevices[] | select(.type == "wlan") | (.soft == "blocked" or .hard == "blocked")] | any')
    bt_opt=$([ "$bt_blocked" = true ] && echo "Turn Bluetooth on" || echo "Turn Bluetooth off")
    wifi_opt=$([ "$wifi_blocked" = true ] && echo "Turn Wi-Fi on" || echo "Turn Wi-Fi off")
    choice=$(printf 'Exit airplane mode (unblock all)\n%s\n%s\n' "$bt_opt" "$wifi_opt" \
      | ${pkgs.fuzzel}/bin/fuzzel --dmenu --prompt 'Radios: ') || exit 0
    case "$choice" in
      "Exit airplane mode (unblock all)") "$rfkill" unblock all ;;
      "Turn Bluetooth on") "$rfkill" unblock bluetooth ;;
      "Turn Bluetooth off") "$rfkill" block bluetooth ;;
      "Turn Wi-Fi on") "$rfkill" unblock wifi ;;
      "Turn Wi-Fi off") "$rfkill" block wifi ;;
    esac
  '';
  barHealth = pkgs.writeShellScript "waybar-bar-health" ''
    export JQ="${pkgs.jq}/bin/jq"
    ${builtins.readFile ./bar-health.sh}
  '';
  # Restarts waybar.service if any active, powered-on sway output has no
  # exclusive bar mapped after a short settle window (gtk-layer-shell's 1 s
  # initial .configure timeout can leave a surface unmapped on resume/hotplug).
  waybarHeal = pkgs.writeShellScript "waybar-heal" ''
    set -u
    systemctl="${pkgs.systemd}/bin/systemctl"
    swaymsg="${pkgs.sway}/bin/swaymsg"
    check() {
      outputs=$($swaymsg -t get_outputs) || return 1
      workspaces=$($swaymsg -t get_workspaces) || return 1
      printf '%s\n%s\n' "$outputs" "$workspaces" | ${barHealth}
    }
    $systemctl --user is-active --quiet waybar.service || exit 0
    $systemctl --user is-active --quiet screen-lock.service && exit 0
    missing=$(check) || exit 0
    [ -z "$missing" ] && exit 0
    # Wait past gtk-layer-shell's 1 s .configure timeout so a bar still mapping
    # on a newly arrived output is not restarted needlessly.
    for _ in 1 2 3 4; do
      ${pkgs.coreutils}/bin/sleep 0.5
      $systemctl --user is-active --quiet waybar.service || exit 0
      $systemctl --user is-active --quiet screen-lock.service && exit 0
      missing=$(check) || exit 0
      [ -z "$missing" ] && exit 0
    done
    echo "waybar-heal: missing bar on $(printf '%s' "$missing" | ${pkgs.coreutils}/bin/tr '\n' ' '), restarting waybar.service"
    $systemctl --user restart waybar.service
  '';
in
{
  programs.waybar = {
    enable = true;
    settings =
      let
        bar = {
          "custom/airplane" = {
            exec = "${airplaneBlock}";
            on-click = "${airplaneMenu}";
            restart-interval = 5;
            return-type = "json";
          };
          "custom/audio" = {
            exec = "${audioBlock}";
            interval = 30;
            on-click = "${pkgs.wireplumber}/bin/wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
            on-scroll-down = "${pkgs.wireplumber}/bin/wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-";
            on-scroll-up = "${pkgs.wireplumber}/bin/wpctl set-volume --limit 1.0 @DEFAULT_AUDIO_SINK@ 5%+";
            return-type = "json";
            signal = 8;
          };
          "custom/battery" = {
            exec = "${batteryBlock}";
            interval = 30;
            return-type = "json";
          };
          "custom/brightness" = {
            exec = "${brightnessBlock}";
            interval = 60;
            return-type = "json";
            signal = 9;
          };
          clock = {
            format = "{:${lib.removePrefix "+" statusStyle.clockFormat}}";
            tooltip-format = "<tt>{calendar}</tt>";
          };
          "custom/cpu" = {
            exec = "${cpuBlock}";
            interval = 10;
            return-type = "json";
          };
          "custom/disk" = {
            exec = "${diskBlock}";
            interval = 60;
            return-type = "json";
          };
          "custom/gpu" = {
            exec = "${gpuBlock}";
            interval = 10;
            return-type = "json";
          };
          "custom/npu" = {
            exec = "${npuBlock}";
            interval = 10;
            return-type = "json";
          };
          "custom/memory" = {
            exec = "${memoryBlock}";
            interval = 10;
            return-type = "json";
          };
          "custom/workspaces" = {
            exec = "${workspacesBlock}";
            on-scroll-down = "${pkgs.sway}/bin/swaymsg workspace next_on_output";
            on-scroll-up = "${pkgs.sway}/bin/swaymsg workspace prev_on_output";
            return-type = "json";
            # The subscription ends when sway restarts; Waybar then reruns it.
            restart-interval = 5;
          };
          "custom/notification" = {
            escape = true;
            exec = "${swayncClient} --subscribe-waybar";
            format = "{icon}";
            format-icons = {
              dnd-none = "󰂛";
              dnd-notification = "󰂛";
              none = "󰂜";
              notification = "󰂚";
            };
            on-click = "${swayncClient} --toggle-panel --skip-wait";
            on-click-right = "${swayncClient} --toggle-dnd --skip-wait";
            return-type = "json";
            tooltip = false;
          };
          "custom/power" = {
            exec = "${powerBlock}";
            interval = 30;
            return-type = "json";
          };
          height = statusStyle.height;
          layer = "top";
          modules-center = [ ];
          modules-left = [
            "custom/workspaces"
            "sway/mode"
          ];
          modules-right = [
            "custom/airplane"
            "network"
            "custom/brightness"
            "custom/audio"
            "custom/cpu"
            "custom/gpu"
            "custom/npu"
            "custom/memory"
            "custom/disk"
            "custom/battery"
            "custom/power"
            "power-profiles-daemon"
            "clock"
            "custom/notification"
            "tray"
          ];
          network = {
            format-disconnected = "󰤭 down";
            format-ethernet = "󰲝 {ifname}";
            format-wifi = "󰤨 {essid} {signalStrength}%";
            tooltip-format = "{ifname}: {ipaddr}/{cidr}\nGateway: {gwaddr}";
            tooltip-format-wifi =
              lib.optionalString (
                osConfig.networking.hostName == "gs-framework-13-pro"
              ) "Intel Wi-Fi 7 BE211 320MHz\n"
              + "{essid}\nInterface: {ifname}\nAddress: {ipaddr}/{cidr}\nGateway: {gwaddr}\nSignal: {signalStrength}% ({signaldBm} dBm)\nFrequency: {frequency} GHz";
          };
          position = "top";
          power-profiles-daemon = {
            format = "{icon}";
            format-icons = {
              balanced = "󰗑";
              default = "󰓅";
              performance = "󰓅";
              power-saver = "󰌪";
            };
            tooltip-format = "Power profile: {profile}\nDriver: {driver}\nClick to cycle profiles.\nActual firmware, CPU and GPU policies: hover the watts pill.";
          };
          spacing = statusStyle.spacing;
          "sway/mode".format = "<span style=\"italic\">{}</span>";
          tray = {
            icon-size = 16;
            spacing = 8;
          };
        };
      in
      {
        # One compact bar on every output.
        mainBar = bar // {
          "custom/cpu" = bar."custom/cpu" // {
            exec = "${cpuBlock} compact";
          };
          "custom/gpu" = bar."custom/gpu" // {
            exec = "${gpuBlock} compact";
          };
          "custom/npu" = bar."custom/npu" // {
            exec = "${npuBlock} compact";
          };
          network = bar.network // {
            format-wifi = "󰤨 {essid}";
          };
        };
      };
    style = ''
      * {
        font-family: ${lib.concatMapStringsSep ", " (family: "\"${family}\"") statusStyle.fontFamilies};
        font-size: ${toString statusStyle.fontSize}px;
        min-height: 0;
      }
      window#waybar {
        background: ${hexToRgba c.bg c.bgAlpha};
        color: ${c.fg};
      }
      /* Each status block is a pill, so adjacent colours never blend. */
      #custom-airplane,
      #network,
      #custom-brightness,
      #custom-audio,
      #custom-cpu,
      #custom-gpu,
      #custom-npu,
      #custom-memory,
      #custom-disk,
      #custom-battery,
      #custom-power,
      #custom-workspaces,
      #power-profiles-daemon,
      #custom-notification,
      #clock {
        margin: ${toString statusStyle.marginVertical}px ${toString statusStyle.marginHorizontal}px;
        padding: 0 ${toString statusStyle.paddingHorizontal}px;
        background: ${hexToRgba c.pill c.pillAlpha};
        border-radius: ${toString statusStyle.radius}px;
      }
      #tray { margin-right: 6px; }
      /* Native modules and audio inherit their palette colours from CSS. */
      #network     { color: ${c.network}; }
      #custom-audio { color: ${c.audio}; }
      #custom-memory { color: ${c.memory}; }
      #power-profiles-daemon { color: ${c.power}; }
      #power-profiles-daemon.performance { color: ${c.batLow}; }
      #clock { color: ${c.fg}; }
      #custom-notification.notification,
      #custom-notification.dnd-notification { color: ${c.batLow}; }
      #custom-workspaces { margin-left: 4px; }
    '';
    systemd.enable = true;
  };
  systemd.user.services.waybar-heal = {
    Service = {
      ExecStart = "${waybarHeal}";
      SuccessExitStatus = "SIGTERM";
      Type = "oneshot";
    };
    Unit = {
      Description = "Restart Waybar if an active sway output has no mapped bar";
      PartOf = [ "sway-session.target" ];
    };
  };
}
