# Wraps each standalone script under ./blocks/ with its PATH and palette env.
{
  lib,
  pkgs,
  palette,
  criticalPct,
}:
let
  c = palette;
  inherit (import ../battery/upower.nix { inherit pkgs; }) upowerBattery;

  # Wraps a standalone bash file with explicit PATH and exported env vars.
  mkBlock =
    {
      name,
      file,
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
    in
    pkgs.writeShellScript name ''
      ${pathPrefix}
      ${envLines}
      ${builtins.readFile file}
    '';

  waybarFmt = pkgs.writeShellScript "waybar-fmt" ''
    PATH="${pkgs.gawk}/bin:$PATH"
    ${builtins.readFile ./waybar-fmt.sh}
  '';
  fmtFreq = pkgs.writeShellScript "fmt-freq" ''exec ${waybarFmt} freq "$@"'';
  fmtBytes = pkgs.writeShellScript "fmt-bytes" ''exec ${waybarFmt} bytes "$@"'';
  gpuBusy = pkgs.writeShellScript "gpu-busy" (builtins.readFile ./gpu-busy.sh);

  tooltipJson = pkgs.writeShellScript "waybar-tooltip-json" ''
    exec ${pkgs.jq}/bin/jq -n -c --arg text "$1" --arg tooltip "$2" \
      '{text: $text, tooltip: ($tooltip | @html)}'
  '';

  powerPolicy = mkBlock {
    name = "waybar-power-policy-details";
    file = ./blocks/power-policy.sh;
    deps = with pkgs; [
      coreutils
      gawk
    ];
  };

  workspaceStrip = pkgs.writeShellScript "workspace-strip" ''
    export JQ="${pkgs.jq}/bin/jq"
    ${builtins.readFile ./workspace-strip.sh}
  '';

  airplaneFmt = pkgs.writeShellScript "waybar-airplane-fmt" ''
    export JQ="${pkgs.jq}/bin/jq" COLOR="${c.fg}"
    ${builtins.readFile ./airplane.sh}
  '';

  barHealth = pkgs.writeShellScript "waybar-bar-health" ''
    export JQ="${pkgs.jq}/bin/jq"
    ${builtins.readFile ./bar-health.sh}
  '';
in
{
  brightness = mkBlock {
    name = "waybar-brightness";
    file = ./blocks/brightness.sh;
    deps = with pkgs; [
      brightnessctl
      gawk
    ];
    env = {
      TOOLTIP_JSON = tooltipJson;
      COLOR_BRIGHTNESS = c.brightness;
    };
  };

  audio = mkBlock {
    name = "waybar-audio";
    file = ./blocks/audio.sh;
    deps = with pkgs; [
      pipewire
      wireplumber
      jq
    ];
  };

  power = mkBlock {
    name = "waybar-power";
    file = ./blocks/power.sh;
    deps = with pkgs; [
      gawk
      jq
    ];
    env = {
      UPOWER_BATTERY = upowerBattery;
      POWER_POLICY = powerPolicy;
      TOOLTIP_JSON = tooltipJson;
      COLOR_MUTED = c.muted;
      COLOR_POWER = c.power;
    };
  };

  battery = mkBlock {
    name = "waybar-battery";
    file = ./blocks/battery.sh;
    deps = with pkgs; [
      gawk
      jq
    ];
    env = {
      UPOWER_BATTERY = upowerBattery;
      WAYBAR_FMT = waybarFmt;
      TOOLTIP_JSON = tooltipJson;
      CRITICAL_PCT = criticalPct;
      COLOR_MUTED = c.muted;
      COLOR_BAT_CHARGE = c.batCharge;
      COLOR_BATTERY = c.battery;
      COLOR_BAT_LOW = c.batLow;
      COLOR_BAT_CRIT = c.batCrit;
    };
  };

  cpu = mkBlock {
    name = "waybar-cpu";
    file = ./blocks/cpu.sh;
    deps = with pkgs; [
      coreutils
      gawk
    ];
    env = {
      FMT_FREQ = fmtFreq;
      TOOLTIP_JSON = tooltipJson;
      COLOR_CPU = c.cpu;
      COLOR_LOAD = c.load;
      COLOR_LOAD_HIGH = c.loadHigh;
    };
  };

  gpu = mkBlock {
    name = "waybar-gpu";
    file = ./blocks/gpu.sh;
    deps = with pkgs; [
      coreutils
      pciutils
      gawk
    ];
    env = {
      GPU_BUSY = gpuBusy;
      FMT_FREQ = fmtFreq;
      TOOLTIP_JSON = tooltipJson;
      COLOR_MUTED = c.muted;
      COLOR_GPU = c.gpu;
      COLOR_LOAD = c.load;
      COLOR_LOAD_HIGH = c.loadHigh;
    };
  };

  npu = mkBlock {
    name = "waybar-npu";
    file = ./blocks/npu.sh;
    env = {
      GPU_BUSY = gpuBusy;
      FMT_FREQ = fmtFreq;
      FMT_BYTES = fmtBytes;
      TOOLTIP_JSON = tooltipJson;
      COLOR_GPU = c.gpu;
      COLOR_LOAD = c.load;
      COLOR_LOAD_HIGH = c.loadHigh;
    };
  };

  memory = mkBlock {
    name = "waybar-memory";
    file = ./blocks/memory.sh;
    env = {
      FMT_BYTES = fmtBytes;
      TOOLTIP_JSON = tooltipJson;
    };
  };

  disk = mkBlock {
    name = "waybar-disk";
    file = ./blocks/disk.sh;
    deps = with pkgs; [
      coreutils
      gawk
      util-linux
      jq
    ];
    env = {
      FMT_BYTES = fmtBytes;
      TOOLTIP_JSON = tooltipJson;
      COLOR_DISK = c.disk;
    };
  };

  # Event-driven workspace strip, redrawn on sway workspace and tick events.
  workspaces = pkgs.writeShellScript "waybar-workspaces" ''
    state="''${XDG_STATE_HOME:-$HOME/.local/state}/sway-groups"
    export OUTPUT="''${WAYBAR_OUTPUT_NAME-}" GROUP_NAMES="$state/names" WS_LABELS="$state/workspaces"
    export FG="${c.fg}" MUTED="${c.muted}" ACCENT="${c.accent}" URGENT="${c.urgent}"
    show() { ${pkgs.sway}/bin/swaymsg -t get_workspaces | ${workspaceStrip}; }
    show
    ${pkgs.sway}/bin/swaymsg -r -t subscribe -m '["workspace","tick"]' | while read -r _; do show; done
  '';

  # Event-driven airplane-mode pill watching rfkill events (zero polling).
  airplane = pkgs.writeShellScript "waybar-airplane" ''
    rfkill="${pkgs.util-linux}/bin/rfkill"
    draw() { "$rfkill" --json 2>/dev/null | ${airplaneFmt}; }
    ${pkgs.coreutils}/bin/stdbuf -oL "$rfkill" event 2>/dev/null | while IFS= read -r _; do
      while IFS= read -r -t 0.05 _; do :; done
      draw
    done
  '';

  airplaneMenu = mkBlock {
    name = "waybar-airplane-menu";
    file = ./blocks/airplane-menu.sh;
    deps = with pkgs; [
      util-linux
      jq
      fuzzel
    ];
  };

  heal = mkBlock {
    name = "waybar-heal";
    file = ./blocks/waybar-heal.sh;
    deps = with pkgs; [
      systemd
      sway
      coreutils
    ];
    env = {
      BAR_HEALTH = barHealth;
    };
  };
}
