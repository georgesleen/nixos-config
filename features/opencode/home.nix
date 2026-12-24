# OpenCode, a coding agent, on the models of the local llama-server. See NOTES.md.
{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:
let
  models = lib.filterAttrs (_: m: !(m.mirrorOnly or false)) (import ../llama-cpp/models.nix);
  toModel = name: m: {
    # Caps the thinking of one reply, in tokens.
    body.thinking_budget_tokens = 2048;
    capabilities = {
      tools = true;
      input = [ "text" ] ++ lib.optional (m ? mmproj) "image";
      output = [ "text" ];
    };
    limit = {
      context = m.settings.ctx-size;
      output = 16384;
    };
    modelID = name;
  };
  rule = effect: action: resource: { inherit action resource effect; };
  home = config.home.homeDirectory;
  secretsGuard = pkgs.writeShellScript "opencode-secrets-guard" ''
    export PATH=${lib.makeBinPath [ pkgs.gnugrep ]}
    ${builtins.readFile ../claude/secrets-guard-match.sh}
  '';
in
{
  programs.opencode = {
    enable = true;
    settings = {
      # Its request competes with the first reply for the one loaded model.
      agents.title.disabled = true;
      # Keeps prompts on this host: no cloud provider is available as a fallback.
      enabled_providers = [ "llama-cpp" ];
      model = "llama-cpp/gemma-4-26b-a4b-qat";
      # The last matching rule wins. A `deny` for `shell` makes OpenCode refuse
      # commands that it cannot parse, so the plugin guards the shell instead.
      permissions = [
        (rule "allow" "*" "*")
        (rule "ask" "shell" "git push*")
        (rule "ask" "shell" "rm *")
        # The JavaScript-only tool, which local models mistake for Python.
        (rule "deny" "execute" "*")
        # Unused tools, whose schemas would ride every request.
        (rule "deny" "automation_*" "*")
        (rule "deny" "opencode_*" "*")
      ]
      ++ lib.mapCartesianProduct ({ action, resource }: rule "deny" action resource) {
        action = [
          "edit"
          "external_directory"
          "glob"
          "grep"
          "read"
        ];
        # Decrypted sops secrets and credential files, as in features/claude.
        resource = [
          "*/run/secrets*"
          "*.env"
          "*.env.*"
          "${home}/.gnupg*"
          "${home}/.ssh*"
        ];
      };
      providers.llama-cpp = {
        models = lib.mapAttrs toModel models;
        name = "llama-server";
        package = "@opencode/ai/providers/openai-compatible";
        settings = {
          apiKey = "none";
          baseURL = "http://127.0.0.1:${toString osConfig.gs.ports.llama-cpp}/v1";
        };
      };
      share = "disabled";
      update = "disable";
    };
  };
  xdg.configFile."opencode/plugins/secrets-guard/server.js".source =
    pkgs.replaceVars ./secrets-guard.js
      { guard = secretsGuard; };
}
