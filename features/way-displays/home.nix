{
  config,
  lib,
  pkgs,
  ...
}:

let
  swaymsg = "${pkgs.sway}/bin/swaymsg";
  wayDisplays = "${pkgs.way-displays}/bin/way-displays";
  systemctl = "${pkgs.systemd}/bin/systemctl";
  notify = "${pkgs.libnotify}/bin/notify-send";

  jq = "${pkgs.jq}/bin/jq";

  # Decision scripts with fixture tests; see `make test`.
  displayMode = pkgs.writeShellScript "display-mode" ''
    export JQ="${jq}"
    ${builtins.readFile ./display-mode.sh}
  '';
  strayWorkspace = pkgs.writeShellScript "stray-workspace" ''
    export JQ="${jq}"
    ${builtins.readFile ./stray-workspace.sh}
  '';

  # The panel and the way-displays pattern for externals; env overrides them.
  names = ''
    INTERNAL="''${INTERNAL:-eDP-1}"
    EXTERNAL="''${EXTERNAL:-!^(DP|HDMI)-}"
    export INTERNAL EXTERNAL
  '';

  lidClosed = ''
    LID_CLOSED=0
    ${pkgs.gnugrep}/bin/grep -qs closed /proc/acpi/button/lid/*/state && LID_CLOSED=1
    export LID_CLOSED
  '';

  # Runs one way-displays invocation per stdin line.
  applyLines = pkgs.writeShellScript "way-displays-apply" ''
    set -f
    while IFS= read -r args; do ${wayDisplays} $args >/dev/null || true; done
  '';
  # Runs one swaymsg command per stdin line.
  swayLines = pkgs.writeShellScript "sway-apply" ''
    while IFS= read -r c; do ${swaymsg} "$c" >/dev/null || true; done
  '';
  # Prints the command that refocuses the focused workspace.
  focusedCmd = ''
    ${swaymsg} -t get_workspaces | ${jq} -r '.[] | select(.focused)
      | if .num >= 1 then "workspace number \(.num)" else "workspace \"\(.name)\"" end'
  '';

  # Transient unit name for the Duplicate wl-mirror.
  mirrorUnit = "display-mirror";
  # Workspace that holds the wl-mirror window on the external. Numbered 0 because
  # swaysome reads every workspace number as unsigned and aborts on the -1 sway
  # reports for a bare name; the Waybar workspace strip shows it as `mirror`.
  mirrorWorkspace = "0:mirror";
  # Numbers of the workspaces Duplicate moved from the external to the panel.
  mirrorMoved = "\${XDG_RUNTIME_DIR}/display-mirror-moved";

  # Turns the panel back on after an unplug, ends a mirror that lost a side,
  # names stray workspaces and refreshes the wallpaper.
  displayHeal = pkgs.writeShellScript "display-heal" ''
    set -u
    ${names}
    outputs=$(${swaymsg} -t get_outputs)
    printf '%s' "$outputs" | ${displayMode} heal | ${applyLines}
    if ${systemctl} --user is-active --quiet ${mirrorUnit} \
      && ! printf '%s' "$outputs" | ${jq} -e --arg i "$INTERNAL" \
        '[.[] | select(.active)] | any(.name == $i) and any(.name != $i)' >/dev/null; then
      ${systemctl} --user stop ${mirrorUnit}
    fi
    ${swaymsg} -t get_workspaces | ${strayWorkspace} | ${swayLines}
    ${systemctl} --user restart wallpaper-refresh.service
    ${lib.optionalString config.programs.waybar.enable "${systemctl} --user restart --no-block waybar-heal.service || true"}
  '';

  # CALLBACK_CMD: reports errors.
  callback = pkgs.writeShellScript "way-displays-callback" ''
    case "''${CALLBACK_LEVEL-}" in
      ERROR | FATAL) ${notify} "Displays" "''${CALLBACK_MSG-}" ;;
    esac
  '';

  # Runs display-heal after each burst of sway output events, so a run always
  # follows the last event.
  outputEvents = pkgs.writeShellScript "display-events" ''
    ${swaymsg} -t subscribe -m '["output"]' | while IFS= read -r _; do
      while IFS= read -r -t 0.3 _; do :; done
      ${displayHeal}
    done
  '';

  # Ends Duplicate on external output `$1`: undoes what mirrorStart changed.
  mirrorStop = pkgs.writeShellScript "display-mirror-stop" ''
    set -u
    ${names}
    ext="$1"
    for t in pointer touchpad; do
      ${swaymsg} "input type:$t map_to_output *" >/dev/null
    done
    touch "${mirrorMoved}"
    if ${swaymsg} -t get_outputs | ${jq} -e --arg e "$ext" 'any(.[]; .name == $e and .active)' >/dev/null; then
      back=$(${focusedCmd})
      while IFS= read -r n; do
        ${swaymsg} "workspace number $n; move workspace to output \"$ext\"" >/dev/null
      done < "${mirrorMoved}"
      ${swaymsg} -t get_workspaces | ${strayWorkspace} --mirror | ${swayLines}
      ${swaymsg} "$back" >/dev/null
    fi
    rm -f "${mirrorMoved}"
  '';

  # Starts Duplicate on external output `$1`: wl-mirror fullscreen on
  # `0:mirror`, the external's other workspaces on the panel, pointers kept on
  # the panel. Stopping the unit runs mirrorStop.
  mirrorStart = pkgs.writeShellScript "display-mirror-start" ''
    set -u
    ${names}
    ext="$1"
    # Runs the command in "$@" every 0.1 s until it succeeds; fails after 5 s.
    poll() {
      for _ in $(${pkgs.coreutils}/bin/seq 50); do
        "$@" && return 0
        ${pkgs.coreutils}/bin/sleep 0.1
      done
      return 1
    }
    both_active() {
      ${swaymsg} -t get_outputs | ${jq} -e --arg i "$INTERNAL" --arg e "$ext" \
        'any(.[]; .name == $i and .active) and any(.[]; .name == $e and .active)' >/dev/null
    }
    mirror_mapped() {
      ${swaymsg} -t get_tree | ${jq} -e \
        'any(.. | objects; .app_id? == "at.yrlf.wl_mirror")' >/dev/null
    }
    fail() {
      ${notify} -t 2500 -u critical "Display mode" "Duplicate: $1"
      ${systemctl} --user stop ${mirrorUnit} 2>/dev/null
      exit 1
    }
    poll both_active || fail "$ext did not turn on"
    back=$(${focusedCmd})
    : > "${mirrorMoved}"
    # wl-mirror maps onto the active workspace of its fullscreen output.
    ${swaymsg} "workspace ${mirrorWorkspace} output \"$ext\"; workspace ${mirrorWorkspace}" >/dev/null
    ${pkgs.systemd}/bin/systemd-run --user --collect --quiet --unit=${mirrorUnit} \
      --setenv=INTERNAL="$INTERNAL" --setenv=EXTERNAL="$EXTERNAL" \
      -p "ExecStopPost=${mirrorStop} $ext" \
      ${pkgs.wl-mirror}/bin/wl-mirror --fullscreen-output "$ext" "$INTERNAL" \
      || fail "wl-mirror did not start"
    poll mirror_mapped || fail "the wl-mirror window did not appear"
    ${swaymsg} -t get_workspaces \
      | ${jq} -r --arg e "$ext" '.[] | select(.output == $e and .num >= 1) | .num' > "${mirrorMoved}"
    while IFS= read -r n; do
      ${swaymsg} "workspace number $n; move workspace to output \"$INTERNAL\"" >/dev/null
    done < "${mirrorMoved}"
    for t in pointer touchpad; do
      ${swaymsg} "input type:$t map_to_output \"$INTERNAL\"" >/dev/null
    done
    ${swaymsg} "$back" >/dev/null
  '';

  # Windows-style display picker (Win+P); `$1` picks a choice without fuzzel.
  modePicker = pkgs.writeShellScriptBin "display-mode-picker" ''
    set -u
    ${names}
    choice="''${1-}"
    [ -n "$choice" ] || choice=$(printf 'Extend\nDuplicate\nInternal only\nExternal only\n' \
      | ${pkgs.fuzzel}/bin/fuzzel --dmenu --prompt 'Display: ') || exit 0
    case "$choice" in
      "Extend") mode=extend ;;
      "Duplicate") mode=duplicate ;;
      "Internal only") mode=internal-only ;;
      "External only") mode=external-only ;;
      *) exit 0 ;;
    esac
    ${lidClosed}
    outputs=$(${swaymsg} -t get_outputs)
    if ! plan=$(printf '%s' "$outputs" | ${displayMode} pick "$mode" 2>&1); then
      ${notify} -t 2500 -u critical "Display mode" "Cannot switch to $choice: $plan"
      exit 0
    fi
    ${systemctl} --user stop ${mirrorUnit} 2>/dev/null || true
    printf '%s\n' "$plan" | ${applyLines}
    if [ "$mode" = duplicate ]; then
      ext=$(printf '%s' "$outputs" | ${jq} -r --arg i "$INTERNAL" '[.[] | select(.name != $i)][0].name')
      ${mirrorStart} "$ext" || exit 0
    fi
    ${notify} -t 1500 "Display mode" "$choice"
  '';

  # Swaps which side of the external the laptop sits on.
  swapSides = pkgs.writeShellScript "swap-monitor-sides" ''
    ${names}
    if ! plan=$(${swaymsg} -t get_outputs | ${displayMode} swap 2>&1); then
      ${notify} -t 2500 "Monitor swap" "$plan"
      exit 0
    fi
    printf '%s\n' "$plan" | ${applyLines}
  '';
in
{
  home.packages = [ modePicker ];

  services.way-displays = {
    enable = true;
    settings = {
      ALIGN = "TOP";
      ARRANGE = "ROW";
      # Externals scale by DPI; the panel is pinned to 1.75 and the Samsung TV to 2.
      AUTO_SCALE = true;
      AUTO_SCALE_MIN = 1.0;
      CALLBACK_CMD = "${callback}";
      DISABLED = {
        "!^eDP-[0-9]".IF = [
          { LID = "CLOSED"; }
        ];
      };
      LOG_THRESHOLD = "INFO";
      MODE = {
        "eDP-1" = {
          HEIGHT = 1920;
          WIDTH = 2880;
        };
      };
      # Laptop left of any external; Mod+Shift+m swaps at runtime.
      ORDER = [
        "eDP-1"
        "!^(DP|HDMI)-"
      ];
      SCALE = {
        "!^Samsung" = 2;
        "eDP-1" = 1.75;
      };
      # Adaptive sync off everywhere.
      VRR_OFF = [ "!^(eDP|DP|HDMI)-" ];
    };
    systemdTarget = "sway-session.target";
  };

  systemd.user.services.display-events = {
    Install.WantedBy = [ "sway-session.target" ];
    Service = {
      ExecStart = "${outputEvents}";
      Restart = "always";
      RestartSec = 2;
    };
    Unit = {
      After = [ "sway-session.target" ];
      Description = "Recover the panel, mirror and workspaces after display changes";
      PartOf = [ "sway-session.target" ];
    };
  };

  wayland.windowManager.sway.extraConfig = ''
    for_window [app_id="at.yrlf.wl_mirror"] move container to workspace ${mirrorWorkspace}
    # Group 1 opens on the panel whenever it is on.
    workspace 11 output eDP-1
  '';

  wayland.windowManager.sway.config.keybindings = {
    "${config.my.modifier}+Shift+m" = "exec ${swapSides}";
    "${config.my.modifier}+Shift+p" = "exec ${lib.getExe modePicker}";
  };
}
