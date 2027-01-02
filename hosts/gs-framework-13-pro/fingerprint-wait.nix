{ pkgs, user, ... }:

let
  led = "/sys/class/leds/chromeos:white:power";

  # Decision script with fixture tests; see `make test`.
  decide = pkgs.writeShellScript "fingerprint-wait-decide" (builtins.readFile ./fingerprint-wait.sh);
  sudoPrompt = import ./sudo-prompt.nix { inherit pkgs; };

  restoreLed = pkgs.writeShellScript "fingerprint-led-restore" ''
    echo chromeos-auto > ${led}/trigger
  '';

  watch = pkgs.writeShellApplication {
    name = "fingerprint-wait";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.dbus
      pkgs.procps
      pkgs.systemd
      pkgs.util-linux
    ];
    text = ''
      notification=

      # Resolves the PID of D-Bus client $1.
      client_pid() {
        local pid
        pid=$(busctl call org.freedesktop.DBus /org/freedesktop/DBus \
          org.freedesktop.DBus GetConnectionUnixProcessID s "$1") || return 1
        printf '%s\n' "''${pid#u }"
      }

      # Shows the command of the sudo process $1.
      show_command() {
        local pid="$1" body
        body=$(${sudoPrompt.text} notification "$(ps -o tty= -p "$pid")" <"/proc/$pid/cmdline")
        [ -n "$body" ] || return 0
        notification=$(runuser -u ${user} -- ${sudoPrompt.show} "Touch the reader to run as root" "$body") || true
      }

      hide_command() {
        runuser -u ${user} -- ${sudoPrompt.hide} "$notification" || true
        notification=
      }

      dbus-monitor --system "interface='net.reactivated.Fprint.Device'" \
        | ${decide} \
        | while read -r state client; do
            if [ "$state" = on ]; then
              pid=$(client_pid "$client") || pid=
              comm=
              if [ -n "$pid" ] && [ -r "/proc/$pid/comm" ]; then
                comm=$(cat "/proc/$pid/comm") || comm=
              fi
              # Hyprlock prints its own prompt and keeps fprintd open across DPMS-off.
              if [ "$comm" != hyprlock ]; then
                echo timer > ${led}/trigger
                echo 250 > ${led}/delay_on
                echo 250 > ${led}/delay_off
                if [ "$comm" = sudo ]; then
                  show_command "$pid" || true
                fi
              fi
            else
              ${restoreLed}
              hide_command
            fi
          done
    '';
  };
in
{
  boot.kernelModules = [ "ledtrig_timer" ];

  # Blinks the power-button LED while fprintd waits for a finger, and shows the
  # command that a sudo without a visible terminal waits to run.
  systemd.services.fingerprint-wait = {
    after = [ "dbus.service" ];
    description = "Show that fprintd waits for a finger, and for which sudo command";
    serviceConfig = {
      ExecStart = "${watch}/bin/fingerprint-wait";
      ExecStopPost = restoreLed;
      Restart = "always";
      RestartSec = 2;
    };
    wantedBy = [ "multi-user.target" ];
  };
}
