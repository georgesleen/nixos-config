# A download mirror of every GGUF model in features/llama-cpp/models.nix. See NOTES.md.

{
  config,
  gs,
  lib,
  pkgs,
  ...
}:

let
  dir = "/srv/models";
  statusDir = "/var/lib/model-mirror-status";
  fetch = import ../llama-cpp/fetch.nix { inherit lib pkgs; };
  program = fetch.fetcher {
    name = "model-mirror-fetch";
    models = import ../llama-cpp/models.nix;
    inherit dir;
    # The laptop has every model it runs; only mirror-only models come from Hugging Face.
    mirrors = [ "http://gs-framework-13-pro.tail9e6fba.ts.net:8081" ];
    upstream = m: m.mirrorOnly or false;
    deferUpstream = true;
    mirrorCurlArgs = [
      "--limit-rate"
      "20M"
    ];
    upstreamCurlArgs = [
      "--limit-rate"
      "2M"
    ];
    statusFile = "${statusDir}/status.json";
  };
in
{
  imports = [
    (gs.timerJob {
      name = "model-mirror-fetch";
      description = "Download missing GGUF models into the model mirror";
      timer = {
        OnBootSec = "30min";
        OnCalendar = "00/6:00";
        Persistent = true;
      };
      service = {
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        unitConfig.RequiresMountsFor = dir;
        serviceConfig = {
          CPUWeight = 10;
          ExecStart = lib.getExe program;
          # Root, after the mount: a tmpfiles rule would touch the automount early in boot.
          ExecStartPre = "+${pkgs.coreutils}/bin/install -d -o model-mirror -g model-mirror -m 0755 ${dir}";
          Group = "model-mirror";
          IOSchedulingClass = "idle";
          IOWeight = 10;
          Nice = 19;
          ProtectHome = true;
          ProtectSystem = "strict";
          ReadWritePaths = [
            dir
            statusDir
          ];
          User = "model-mirror";
        };
      };
    })
    (gs.statusPage {
      name = "model-mirror-status";
      port = config.gs.ports.model-mirror-status;
      root = statusDir;
    })
  ];
  gs.ports.model-mirror-status = 8089;
  systemd.tmpfiles.rules = [
    "d ${statusDir} 0755 model-mirror model-mirror -"
    ''f ${statusDir}/status.json 0644 model-mirror model-mirror - {"present":0,"total":0,"gib":0,"last_run":"never"}''
  ];
  users.groups.model-mirror = { };
  users.users.model-mirror = {
    group = "model-mirror";
    isSystemUser = true;
  };
}
