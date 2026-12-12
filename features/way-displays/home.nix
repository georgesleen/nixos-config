{
  config,
  lib,
  pkgs,
  ...
}:

let
  swaymsg = "${pkgs.sway}/bin/swaymsg";
  wayDisplays = "${pkgs.way-displays}/bin/way-displays";
  notify = "${pkgs.libnotify}/bin/notify-send";
  jq = "${pkgs.jq}/bin/jq";

  # Wraps a standalone script under ./scripts/ with explicit PATH and env.
  mkScript =
    {
      name,
      file,
      bin ? false,
      deps ? [ ],
      env ? { },
    }:
    let
      pathPrefix = lib.optionalString (deps != [ ]) ''
        export PATH="${lib.makeBinPath deps}:$PATH"
      '';
      envLines = lib.concatStringsSep "\n" (
        lib.mapAttrsToList (k: v: "export ${k}=${lib.escapeShellArg (toString v)}") env
      );
      body = ''
        ${pathPrefix}
        ${envLines}
        ${builtins.readFile file}
      '';
    in
    if bin then pkgs.writeShellScriptBin name body else pkgs.writeShellScript name body;

  # Decision scripts with fixture tests; see `make test`.
  displayMode = pkgs.writeShellScript "display-mode" ''
    export JQ="${jq}"
    ${builtins.readFile ./display-mode.sh}
  '';
  strayWorkspace = pkgs.writeShellScript "stray-workspace" ''
    export JQ="${jq}"
    ${builtins.readFile ./stray-workspace.sh}
  '';

  # Runs one way-displays / swaymsg command per stdin line.
  applyLines = pkgs.writeShellScript "way-displays-apply" ''
    set -f
    while IFS= read -r args; do ${wayDisplays} $args >/dev/null || true; done
  '';
  swayLines = pkgs.writeShellScript "sway-apply" ''
    while IFS= read -r c; do ${swaymsg} "$c" >/dev/null || true; done
  '';

  # Transient unit and workspace for Duplicate mode (wl-mirror).
  # Numbered 0 because swaysome aborts on the -1 sway reports for a bare name.
  mirrorUnit = "display-mirror";
  mirrorWorkspace = "0:mirror";
  mirrorMoved = "\${XDG_RUNTIME_DIR}/display-mirror-moved";

  displayHeal = mkScript {
    name = "display-heal";
    file = ./scripts/display-heal.sh;
    deps = with pkgs; [
      sway
      jq
      systemd
    ];
    env = {
      DISPLAY_MODE = displayMode;
      APPLY_LINES = applyLines;
      STRAY_WORKSPACE = strayWorkspace;
      SWAY_LINES = swayLines;
      MIRROR_UNIT = mirrorUnit;
      WAYBAR_ENABLED = if config.programs.waybar.enable then "1" else "0";
    };
  };

  mirrorStop = pkgs.writeShellScript "display-mirror-stop" ''
    export PATH="${
      lib.makeBinPath (
        with pkgs;
        [
          sway
          jq
          coreutils
        ]
      )
    }:$PATH"
    export MIRROR_MOVED="${mirrorMoved}"
    export STRAY_WORKSPACE="${strayWorkspace}"
    export SWAY_LINES="${swayLines}"
    ${builtins.readFile ./scripts/mirror-stop.sh}
  '';

  mirrorStart = pkgs.writeShellScript "display-mirror-start" ''
    export PATH="${
      lib.makeBinPath (
        with pkgs;
        [
          sway
          jq
          coreutils
          libnotify
          systemd
          wl-mirror
        ]
      )
    }:$PATH"
    export MIRROR_UNIT="${mirrorUnit}"
    export MIRROR_WORKSPACE="${mirrorWorkspace}"
    export MIRROR_MOVED="${mirrorMoved}"
    export MIRROR_STOP="${mirrorStop}"
    ${builtins.readFile ./scripts/mirror-start.sh}
  '';

  modePicker = mkScript {
    name = "display-mode-picker";
    bin = true;
    file = ./scripts/display-mode-picker.sh;
    deps = with pkgs; [
      fuzzel
      gnugrep
      sway
      jq
      libnotify
      systemd
    ];
    env = {
      DISPLAY_MODE = displayMode;
      APPLY_LINES = applyLines;
      MIRROR_UNIT = mirrorUnit;
      MIRROR_START = mirrorStart;
    };
  };

  # CALLBACK_CMD: reports errors.
  callback = pkgs.writeShellScript "way-displays-callback" ''
    case "''${CALLBACK_LEVEL-}" in
      ERROR | FATAL) ${notify} "Displays" "''${CALLBACK_MSG-}" ;;
    esac
  '';

  # Runs display-heal after each burst of sway output events.
  outputEvents = pkgs.writeShellScript "display-events" ''
    ${swaymsg} -t subscribe -m '["output"]' | while IFS= read -r _; do
      while IFS= read -r -t 0.3 _; do :; done
      ${displayHeal}
    done
  '';

  # Swaps which side of the external the laptop sits on.
  swapSides = pkgs.writeShellScript "swap-monitor-sides" ''
    export INTERNAL="''${INTERNAL:-eDP-1}" EXTERNAL="''${EXTERNAL:-!^(DP|HDMI)-}"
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
