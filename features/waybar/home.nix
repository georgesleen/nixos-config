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

  blocks = import ./blocks.nix {
    inherit lib pkgs;
    palette = c;
    criticalPct = thresh.criticalPct;
  };
  swayncClient = "${pkgs.swaynotificationcenter}/bin/swaync-client";
  wifiHeader = lib.optionalString (
    osConfig.gs.desktop.wifiLabel != null
  ) "${osConfig.gs.desktop.wifiLabel}\n";
in
{
  programs.waybar = {
    enable = true;
    # One compact bar on every output.
    settings.mainBar = {
      height = statusStyle.height;
      layer = "top";
      position = "top";
      spacing = statusStyle.spacing;

      modules-left = [
        "custom/workspaces"
        "sway/mode"
      ];
      modules-center = [ ];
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

      "custom/airplane" = {
        exec = "${blocks.airplane}";
        on-click = "${blocks.airplaneMenu}";
        restart-interval = 5;
        return-type = "json";
      };
      "custom/audio" = {
        exec = "${blocks.audio}";
        interval = 30;
        on-click = "${pkgs.wireplumber}/bin/wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
        on-scroll-down = "${pkgs.wireplumber}/bin/wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-";
        on-scroll-up = "${pkgs.wireplumber}/bin/wpctl set-volume --limit 1.0 @DEFAULT_AUDIO_SINK@ 5%+";
        return-type = "json";
        signal = 8;
      };
      "custom/battery" = {
        exec = "${blocks.battery}";
        interval = 30;
        return-type = "json";
      };
      "custom/brightness" = {
        exec = "${blocks.brightness}";
        interval = 60;
        return-type = "json";
        signal = 9;
      };
      "custom/cpu" = {
        exec = "${blocks.cpu} compact";
        interval = 10;
        return-type = "json";
      };
      "custom/disk" = {
        exec = "${blocks.disk}";
        interval = 60;
        return-type = "json";
      };
      "custom/gpu" = {
        exec = "${blocks.gpu} compact";
        interval = 10;
        return-type = "json";
      };
      "custom/memory" = {
        exec = "${blocks.memory}";
        interval = 10;
        return-type = "json";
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
      "custom/npu" = {
        exec = "${blocks.npu} compact";
        interval = 10;
        return-type = "json";
      };
      "custom/power" = {
        exec = "${blocks.power}";
        interval = 30;
        return-type = "json";
      };
      "custom/workspaces" = {
        exec = "${blocks.workspaces}";
        on-scroll-down = "${pkgs.sway}/bin/swaymsg workspace next_on_output";
        on-scroll-up = "${pkgs.sway}/bin/swaymsg workspace prev_on_output";
        # The subscription ends when sway restarts; Waybar then reruns it.
        restart-interval = 5;
        return-type = "json";
      };

      clock = {
        format = "{:${lib.removePrefix "+" statusStyle.clockFormat}}";
        tooltip-format = "<tt>{calendar}</tt>";
      };
      network = {
        format-disconnected = "󰤭 down";
        format-ethernet = "󰲝 {ifname}";
        format-wifi = "󰤨 {essid}";
        tooltip-format = "{ifname}: {ipaddr}/{cidr}\nGateway: {gwaddr}";
        tooltip-format-wifi = "${wifiHeader}{essid}\nInterface: {ifname}\nAddress: {ipaddr}/{cidr}\nGateway: {gwaddr}\nSignal: {signalStrength}% ({signaldBm} dBm)\nFrequency: {frequency} GHz";
      };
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
      "sway/mode".format = "<span style=\"italic\">{}</span>";
      tray = {
        icon-size = 16;
        spacing = 8;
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
      ExecStart = "${blocks.heal}";
      SuccessExitStatus = "SIGTERM";
      Type = "oneshot";
    };
    Unit = {
      Description = "Restart Waybar if an active sway output has no mapped bar";
      PartOf = [ "sway-session.target" ];
    };
  };
}
