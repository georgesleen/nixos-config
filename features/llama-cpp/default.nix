# Local LLMs via the llama-server router, for offline work. See NOTES.md.

{
  config,
  lib,
  pkgs,
  ...
}:

let
  modelsDir = "/var/lib/llama-cpp/models";
  models = import ./models.nix;
  filesOf =
    m:
    [ m.model ]
    ++ m.files or [ ]
    ++ lib.optional (m ? mmproj) m.mmproj
    ++ lib.optional (m ? draft) m.draft;
  local = m: file: "${modelsDir}/${m.repo}/${file}";
  manifest = pkgs.writeText "llama-models.tsv" (
    lib.concatMapStrings (
      m:
      lib.concatMapStrings (
        file: "https://huggingface.co/${m.repo}/resolve/${m.rev}/${file}\t${m.repo}/${file}\n"
      ) (filesOf m)
    ) (lib.attrValues models)
  );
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
          ctx-size = 131072;
          flash-attn = "on";
          n-gpu-layers = "all";
          # Unloads an idle model, releasing its memory.
          sleep-idle-seconds = 1800;
          # Leaves CPU threads free for sway and Wayland input.
          threads = 12;
        };
      }
      // lib.mapAttrs preset models
    )
  );
  fetchPlan = pkgs.writeShellScript "models-fetch" (builtins.readFile ./models-fetch.sh);
  fetchRun = pkgs.writeShellApplication {
    name = "llama-models-fetch";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
    ];
    text = ''
      MODELS_DIR=${modelsDir} ${fetchPlan} <${manifest} |
        while IFS="$(printf '\t')" read -r url path; do
          dest="${modelsDir}/$path"
          mkdir -p "$(dirname "$dest")"
          echo "fetching $path"
          curl --fail --location --retry 5 --continue-at - --output "$dest.part" "$url"
          mv "$dest.part" "$dest"
        done
    '';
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
    SupplementaryGroups = [
      "render"
      "video"
    ];
    User = "llama-cpp";
  };
  systemd.services.llama-models-fetch = {
    description = "Download llama-server GGUF models in the background";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    restartTriggers = [ manifest ];
    serviceConfig = background // {
      ExecStart = lib.getExe fetchRun;
      Group = "llama-cpp";
      ProtectHome = true;
      ProtectSystem = "strict";
      StateDirectory = "llama-cpp";
      Type = "oneshot";
      User = "llama-cpp";
    };
  };
  users.groups.llama-cpp = { };
  users.users.llama-cpp = {
    group = "llama-cpp";
    home = "/var/lib/llama-cpp";
    isSystemUser = true;
  };
}
