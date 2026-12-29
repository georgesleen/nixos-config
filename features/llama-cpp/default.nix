# Local LLMs via the llama-server router, for offline work. See NOTES.md.

{
  config,
  lib,
  pkgs,
  ...
}:

let
  modelsDir = "/var/lib/llama-cpp/models";
  fetch = import ./fetch.nix { inherit lib pkgs; };
  models = lib.filterAttrs (_: m: !(m.mirrorOnly or false)) (import ./models.nix);
  local = m: file: "${modelsDir}/${m.repo}/${file}";
  preset =
    _: m:
    {
      model = local m m.model;
    }
    // lib.optionalAttrs (m ? mmproj) { mmproj = local m m.mmproj; }
    // lib.optionalAttrs (m ? draft) { model-draft = local m m.draft; }
    // m.settings or { };
  presets = pkgs.writeText "llama-models.ini" (
    "version = 1\n\n"
    + lib.generators.toINI { } (
      {
        # Defaults for every model; a model's own settings override them.
        "*" = {
          cache-type-k = "q8_0";
          cache-type-v = "q8_0";
          # Caps the RAM prompt cache, which defaults to 8 GiB.
          cache-ram = 2048;
          # Caps per-slot SWA/recurrent checkpoints (default 32), which otherwise fill host RAM.
          ctx-checkpoints = 4;
          ctx-size = 131072;
          flash-attn = "on";
          # Shares the full ctx-size across slots; explicit parallel otherwise splits it per slot.
          kv-unified = true;
          n-gpu-layers = "all";
          # Keeps one spare slot for titles without 4-way GPU contention or extra SWA buffers.
          parallel = 2;
          # Unloads an idle model, releasing its memory.
          sleep-idle-seconds = 1800;
          # Leaves CPU threads free for sway and Wayland input.
          threads = 12;
        };
      }
      // lib.mapAttrs preset models
    )
  );
  fetchRun = fetch.fetcher {
    name = "llama-models-fetch";
    inherit models;
    dir = modelsDir;
    mirrors = [ "https://models.media.georgesleen.com" ];
  };
  # Yields CPU and NVMe I/O to interactive desktop apps.
  background = {
    CPUWeight = 10;
    IOSchedulingClass = "idle";
    IOWeight = 10;
    Nice = 19;
  };
in
{
  gs.ports.llama-cpp = 8080;
  gs.ports.llama-models-share = 8081;
  # Lets the gs-pi4 model mirror copy these files over the tailnet.
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ config.gs.ports.llama-models-share ];
  services.llama-cpp = {
    enable = true;
    settings = {
      models-max = 1;
      models-preset = presets;
      port = config.gs.ports.llama-cpp;
    };
  };
  systemd.services.llama-cpp.serviceConfig = background // {
    DynamicUser = lib.mkForce false;
    Group = "llama-cpp";
    # GPU buffers are not charged to the cgroup; this bounds host RAM and page cache.
    MemoryHigh = "8G";
    # Under global memory pressure the kernel kills the model, not the desktop.
    OOMScoreAdjust = 1000;
    SupplementaryGroups = [
      "render"
      "video"
    ];
    User = "llama-cpp";
  };
  # The kernel reclaims the model's caches before the desktop's memory.
  systemd.slices.user.sliceConfig.MemoryLow = "6G";
  systemd.services.llama-models-fetch = {
    description = "Download llama-server GGUF models in the background";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    restartTriggers = [ (fetch.manifest { inherit models; }) ];
    serviceConfig = background // {
      ExecStart = lib.getExe fetchRun;
      Group = "llama-cpp";
      ProtectHome = true;
      ProtectSystem = "strict";
      StateDirectory = "llama-cpp";
      Type = "exec";
      User = "llama-cpp";
    };
  };
  systemd.services.llama-models-share = {
    description = "Serve the llama-server GGUF models to the tailnet";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = background // {
      DynamicUser = true;
      ExecStart = "${lib.getExe pkgs.darkhttpd} ${modelsDir} --port ${toString config.gs.ports.llama-models-share} --no-server-id";
      NoNewPrivileges = true;
      PrivateDevices = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      Restart = "on-failure";
    };
  };
  users.groups.llama-cpp = { };
  users.users.llama-cpp = {
    group = "llama-cpp";
    home = "/var/lib/llama-cpp";
    isSystemUser = true;
  };
}
