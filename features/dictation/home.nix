# Push-to-talk dictation: hold Escape, speak, release. Voxtype records and
# types; whisper-npu transcribes and dictation-cleanup tidies the text, both on
# the NPU. See NOTES.md.

{
  lib,
  osConfig,
  pkgs,
  ...
}:

let
  ports = osConfig.gs.ports;
  voxtype = lib.getExe pkgs.voxtype;
  # Pipes a transcript through one dictation-cleanup route.
  postProcess =
    route:
    "${lib.getExe pkgs.curl} -sf --data-binary @- http://127.0.0.1:${toString ports.dictation-cleanup}/${route}";
  python = pkgs.python3.withPackages (packages: [ packages.openvino-genai ]);

  # An OpenVINO model from Hugging Face, pinned per file to one revision.
  hfModel =
    {
      repo,
      revision,
      files,
    }:
    pkgs.linkFarm (baseNameOf repo) (
      lib.mapAttrsToList (name: hash: {
        inherit name;
        path = pkgs.fetchurl {
          url = "https://huggingface.co/${repo}/resolve/${revision}/${name}";
          inherit hash;
        };
      }) files
    );
  whisperModel = hfModel {
    repo = "OpenVINO/whisper-large-v3-turbo-int8-ov";
    revision = "b568445dd5dc8c695bde596f8acbb4694fd6ba64";
    files = {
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
  };
  cleanupModel = hfModel {
    repo = "OpenVINO/Qwen3-8B-int4-cw-ov";
    revision = "27ae5b116eb7e6df79bac2ca7b7c0c9f63f79cb7";
    files = {
      "added_tokens.json" = "sha256-wChLWC4UmH+9PVossr0TkIQ3HtmsuuSIgpockAgzxoA=";
      "chat_template.jinja" = "sha256-pV7hsWYBKLcJhyPgq82SyqB4gGEFHGLVHL6H2c8ZdNg=";
      "config.json" = "sha256-6nRM3UBWfaJjWiefz5XVQsJ1mk5Hp7a3n9UtHxFZT4M=";
      "generation_config.json" = "sha256-ZNht8hc5AcWDiZdL3iH30quet9efNaM3dTMp05zyZcA=";
      "merges.txt" = "sha256-iDHk8aBERxNA98CoPXvXEwaluGfpX9hw900MUwipBNU=";
      "openvino_config.json" = "sha256-8IMiP45aiVElQTdMdiKvFjqv8HsRJWOIzLUoB3mdzJ8=";
      "openvino_detokenizer.bin" = "sha256-1zCT9yyA68r/t2oZJycXDs08agbE31LfDnaz9wrZ1/c=";
      "openvino_detokenizer.xml" = "sha256-EyR9aHrWUeDSEoVxmJbyTcrCBuElmGOtbu5JPcUhfpA=";
      "openvino_model.bin" = "sha256-Niu4Y3BZUBjs+ARD3kOMaZ9/dZgIDL3nWxt9IeXkxSI=";
      "openvino_model.xml" = "sha256-KXLOj1ZimOruvqb1A+DitdcuFqPTK4gxp+tD5l0d78A=";
      "openvino_tokenizer.bin" = "sha256-Y8YT4EHi1/hPc3bWtii3LIryklm00bJ1QANfDZ7wNLM=";
      "openvino_tokenizer.xml" = "sha256-zuNFFWhsTIxEwSdsgnknPEV8rmhJep8qW8pTHh/3KWw=";
      "special_tokens_map.json" = "sha256-doYudlJmuFqpRZdn4zy68Tlw8yeg6I0cZYRsLd06Hs0=";
      "tokenizer_config.json" = "sha256-RDv6Yp6xY4ehLtv5Knb2pvELKvO1PYe6FVCt/PRff6A=";
      "tokenizer.json" = "sha256-rrEzB6cazY/oGGHZStVKtonfdzMYgJ7tPL55S0SS2uQ=";
      "vocab.json" = "sha256-yhDX6fs+0YV13R4neiV5wW0QjjLydDloSvoOELFECRA=";
    };
  };

  # tldr example pages that command mode checks a drafted command against.
  tldrPages = pkgs.fetchzip {
    url = "https://github.com/tldr-pages/tldr/releases/download/v2.3/tldr-pages.en.zip";
    hash = "sha256-kwjItyBMim0YAu8sruZhyiuuVDFYzK2FmmrlVrKsES4=";
    stripRoot = false;
  };

  # A resident OpenVINO server on the NPU; the compiled model is cached because
  # a cold NPU compile takes minutes.
  npuService = name: description: environment: {
    Install.WantedBy = [ "sway-session.target" ];
    Service = {
      CacheDirectory = name;
      Environment = environment;
      ExecStart = "${python}/bin/python ${./. + "/${name}.py"}";
      Restart = "on-failure";
      RestartSec = "5s";
    };
    Unit = {
      After = [ "sway-session.target" ];
      Description = description;
      PartOf = [ "sway-session.target" ];
    };
  };
in
{
  services.voxtype = {
    enable = true;
    # Replaces the module's PATH, which lacks the sh that runs post_process.
    environment.PATH = lib.makeBinPath [
      pkgs.bash
      pkgs.coreutils
      pkgs.which
    ];
    settings = {
      # Sway calls `voxtype record` on the push-to-talk key.
      hotkey.enabled = false;
      # A paste keeps newlines from pressing Enter in chat boxes and terminals;
      # Ctrl+Shift+V pastes the clipboard in kitty and as plain text in browsers.
      output.mode = "paste";
      output.paste_keys = "ctrl+shift+v";
      output.restore_clipboard = true;
      # The pasted text already shows the transcript.
      output.notification.on_transcription = false;
      # On any cleanup failure Voxtype pastes the raw transcript.
      output.post_process = {
        command = postProcess "cleanup";
        timeout_ms = 10000;
      };
      # Ctrl+Esc: the request becomes a shell command, pasted but not run.
      profiles.command = {
        post_process_command = postProcess "command";
        post_process_timeout_ms = 10000;
      };
      whisper = {
        mode = "remote";
        remote_endpoint = "http://127.0.0.1:${toString ports.whisper-npu}";
        remote_model = "whisper-large-v3-turbo";
        language = "en";
      };
    };
  };
  systemd.user.services.voxtype.Unit = rec {
    After = Wants;
    Wants = [
      "dictation-cleanup.service"
      "whisper-npu.service"
    ];
  };
  systemd.user.services.dictation-cleanup =
    npuService "dictation-cleanup" "Dictation cleanup LLM on the NPU"
      [
        "CLEANUP_CACHE=%C/dictation-cleanup"
        "CLEANUP_DEVICE=NPU"
        "CLEANUP_MODEL=${cleanupModel}"
        "CLEANUP_PORT=${toString ports.dictation-cleanup}"
        "CLEANUP_TLDR_PAGES=${tldrPages}"
      ];
  systemd.user.services.whisper-npu =
    npuService "whisper-npu" "Whisper transcription server on the NPU"
      [
        "WHISPER_CACHE=%C/whisper-npu"
        "WHISPER_DEVICE=NPU"
        "WHISPER_MODEL=${whisperModel}"
        "WHISPER_PORT=${toString ports.whisper-npu}"
      ];
  wayland.windowManager.sway.config.keybindings = {
    "--no-repeat F13" = "exec ${voxtype} record start";
    "--no-repeat Ctrl+F13" = "exec ${voxtype} record start --profile command";
    # Either release stops, whichever key the user lets go of first.
    "--release F13" = "exec ${voxtype} record stop";
    "--release Ctrl+F13" = "exec ${voxtype} record stop";
  };
}
