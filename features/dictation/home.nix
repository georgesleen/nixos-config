# Push-to-talk dictation: hold Escape, speak, release. Voxtype records and
# types; whisper-npu transcribes on the NPU. See NOTES.md.

{
  lib,
  osConfig,
  pkgs,
  ...
}:

let
  port = toString osConfig.gs.ports.whisper-npu;
  voxtype = lib.getExe pkgs.voxtype;
  modelRepo = "OpenVINO/whisper-large-v3-turbo-int8-ov";
  modelRevision = "b568445dd5dc8c695bde596f8acbb4694fd6ba64";
  modelFiles = {
    "added_tokens.json" = "sha256-PFH2bEwh+eEmlwB48RrnenjHSu6N9gbunauobkZxCOA=";
    "config.json" = "sha256-v9ksCXVHqxLLQquugAi+WlmpH9xas5rM4kSJ64o+ioY=";
    "generation_config.json" = "sha256-Rhf8ykWK87kaEDFDqqyRnBq2aAtVLXq9EIEbcki9d7Q=";
    "merges.txt" = "sha256-LfKZCjleNejfvHUR4IwS1WAY2NBGkeATPl1jsh4VTcY=";
    "normalizer.json" = "sha256-vxxQfchyTKnPmQNkDaz7adri8A7e5PIc66EGpzkvJt0=";
    "openvino_config.json" = "sha256-naOOiM7Aaa1UaZ1ifxxZ02w2o9+1S14btc/fWDLvrwM=";
    "openvino_decoder_model.bin" = "sha256-wGSZHLr8Q4FWfSmXK3AT3CQCbenDJtA+sebk/ESqlZ8=";
    "openvino_decoder_model.xml" = "sha256-rrCfr78cDL+EuvMPRnY0NgBYIvrzs2U1m43gqgTwMEc=";
    "openvino_detokenizer.bin" = "sha256-8rPEeCWhCJUl/2XAyOSSceHe5ppAGgT8gnrC3lt3ZuQ=";
    "openvino_detokenizer.xml" = "sha256-bhBqFPFLB3G0a3lIqZsdgZ/5OyRVt9qPR3Yaudup3FY=";
    "openvino_encoder_model.bin" = "sha256-BZCo81+W1XgBxVmQAo2ReCGschAm40t/P1nXVh/JCOY=";
    "openvino_encoder_model.xml" = "sha256-YHE9TtOorI7gIOEcRzfsJ20UyrxqCCU3vd8sALps4HA=";
    "openvino_tokenizer.bin" = "sha256-rfo9mikg0PMUEhJwqWCrMx7A8Fg4VEu47KqkIigqb9Q=";
    "openvino_tokenizer.xml" = "sha256-y6ME57rVR3O50svM+8hQERfs8uPA9PUzF0Kgo8n+7ZM=";
    "preprocessor_config.json" = "sha256-ZUzxjT4WO5SM6vl2baVs4LUt4mXVhnPPYck3bxJr1Jk=";
    "special_tokens_map.json" = "sha256-uupOoJNy60/KhrTkNGE5/XPLgH1Qh+neCUjpcXOcPnQ=";
    "tokenizer_config.json" = "sha256-PHWUDfzjopT8pwQaX6/wEWd/G2j6heR1EbuM9tzK3tY=";
    "tokenizer.json" = "sha256-XBvzDJ5xbhR3vt74RrAb4AE9rsuJ6ePveribI8F43xs=";
    "vocab.json" = "sha256-Z4jICwgumw0TkxR9Oj5iuhkoWsDIKs6OXvAPN+rViXE=";
  };
  model = pkgs.linkFarm "whisper-large-v3-turbo-int8-ov" (
    lib.mapAttrsToList (name: hash: {
      inherit name;
      path = pkgs.fetchurl {
        url = "https://huggingface.co/${modelRepo}/resolve/${modelRevision}/${name}";
        inherit hash;
      };
    }) modelFiles
  );
  python = pkgs.python3.withPackages (packages: [ packages.openvino-genai ]);
in
{
  services.voxtype = {
    enable = true;
    settings = {
      # Sway calls `voxtype record` on the push-to-talk key.
      hotkey.enabled = false;
      whisper = {
        mode = "remote";
        remote_endpoint = "http://127.0.0.1:${port}";
        remote_model = "whisper-large-v3-turbo";
        language = "en";
      };
    };
  };
  systemd.user.services.voxtype.Unit = {
    After = [ "whisper-npu.service" ];
    Wants = [ "whisper-npu.service" ];
  };
  systemd.user.services.whisper-npu = {
    Install.WantedBy = [ "sway-session.target" ];
    Service = {
      # OpenVINO caches the compiled NPU model here; a cold compile takes minutes.
      CacheDirectory = "whisper-npu";
      Environment = [
        "WHISPER_CACHE=%C/whisper-npu"
        "WHISPER_DEVICE=NPU"
        "WHISPER_MODEL=${model}"
        "WHISPER_PORT=${port}"
      ];
      ExecStart = "${python}/bin/python ${./whisper-npu.py}";
      Restart = "on-failure";
      RestartSec = "5s";
    };
    Unit = {
      After = [ "sway-session.target" ];
      Description = "Whisper transcription server on the NPU";
      PartOf = [ "sway-session.target" ];
    };
  };
  wayland.windowManager.sway.config.keybindings = {
    "--no-repeat F13" = "exec ${voxtype} record start";
    "--release F13" = "exec ${voxtype} record stop";
  };
}
