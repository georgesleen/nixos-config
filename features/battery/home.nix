{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (import ./battery-thresholds.nix) criticalPct lowPct;
  # Threshold and transition logic, split out so it is testable without a
  # real battery or notification daemon; tests run by `make test`.
  batteryLevel = pkgs.writeShellScript "battery-level" (builtins.readFile ./battery-level.sh);
  upowerParse = pkgs.writeShellScript "upower-parse" ''
    export JQ="${pkgs.jq}/bin/jq"
    ${builtins.readFile ./upower-parse.sh}
  '';

  batteryNotify = pkgs.writeShellScript "battery-notify" ''
    set -euo pipefail

    busctl_bin="${pkgs.systemd}/bin/busctl"
    jq_bin="${pkgs.jq}/bin/jq"
    notify_send="${pkgs.libnotify}/bin/notify-send"
    head_bin="${pkgs.coreutils}/bin/head"
    mkdir_bin="${pkgs.coreutils}/bin/mkdir"
    cat_bin="${pkgs.coreutils}/bin/cat"
    echo_bin="${pkgs.coreutils}/bin/echo"
    sleep_bin="${pkgs.coreutils}/bin/sleep"
    systemctl_bin="${pkgs.systemd}/bin/systemctl"
    battery_level_bin="${batteryLevel}"

    read_battery() {
      "$busctl_bin" --json=short call org.freedesktop.UPower "$1" \
        org.freedesktop.DBus.Properties GetAll s org.freedesktop.UPower.Device 2>/dev/null \
        | ${upowerParse} \
        | "$jq_bin" -r '[.percentage, .state] | @tsv'
    }

    bat=$("$busctl_bin" --json=short call org.freedesktop.UPower /org/freedesktop/UPower \
      org.freedesktop.UPower EnumerateDevices 2>/dev/null \
      | "$jq_bin" -r '.data[0][] | select(test("battery|BAT"; "i"))' | "$head_bin" -n 1)
    if [ -z "$bat" ]; then
      exit 0
    fi

    IFS=$'\t' read -r pct state < <(read_battery "$bat")

    if [ -z "$pct" ]; then
      exit 0
    fi

    cache_dir="''${XDG_CACHE_HOME:-$HOME/.cache}/battery-notify"
    "$mkdir_bin" -p "$cache_dir"
    last_file="$cache_dir/last"
    last="none"
    if [ -f "$last_file" ]; then
      last="$("$cat_bin" "$last_file")"
    fi

    # What to do this tick (thresholds and the already-warned transitions)
    # is decided by battery-level.sh, which has fixture tests run by
    # `make test`. This half only acts on the answer.
    action=$("$battery_level_bin" "$pct" "$state" "$last" ${toString criticalPct} ${toString lowPct})

    case "$action" in
      reset)
        "$echo_bin" "none" > "$last_file"
        exit 0
        ;;
      silent-low)
        exit 0
        ;;
      notify-low)
        "$notify_send" -u normal "Battery low" "Battery at $pct%"
        "$echo_bin" "low" > "$last_file"
        exit 0
        ;;
      notify-critical | silent-critical)
        if [ "$action" = "notify-critical" ]; then
          msg="Battery at $pct% - hibernating in 60 seconds unless plugged in"
          # A switch since boot can move the firmware e820 map, and resume
          # then rejects the image (seen on the T480s). Still hibernate: a
          # dead battery loses the session anyway.
          if [ -e /run/booted-system ] && [ -e /nix/var/nix/profiles/system ] && ! [ /run/booted-system -ef /nix/var/nix/profiles/system ]; then
            msg="$msg. System was rebuilt since boot: resume will likely fail, save your work now"
          fi
          "$notify_send" -u critical "Battery critical" "$msg"
          "$echo_bin" "critical" > "$last_file"
        fi

        "$sleep_bin" 60

        # Re-read after the grace period: the charger may have gone in.
        IFS=$'\t' read -r pct state < <(read_battery "$bat")

        recheck=$("$battery_level_bin" "$pct" "$state" critical ${toString criticalPct} ${toString lowPct})
        if [ "$recheck" = "silent-critical" ]; then
          "$systemctl_bin" hibernate
        fi
        exit 0
        ;;
    esac
  '';
in
{
  systemd.user.services.battery-notify = {
    Service = {
      ExecStart = "${batteryNotify}";
      Type = "oneshot";
    };
    Unit = {
      Description = "Battery low/critical notifications";
    };
  };

  systemd.user.timers.battery-notify = {
    Install = {
      WantedBy = [ "timers.target" ];
    };
    Timer = {
      OnBootSec = "2m";
      OnUnitActiveSec = "30s";
    };
    Unit = {
      Description = "Battery notification timer";
    };
  };
}
