# Skills, MCP servers and instructions for every coding agent. See NOTES.md.
{
  config,
  inputs,
  pkgs,
  ...
}:

let
  home = config.home.homeDirectory;
  instructions = config.lib.file.mkOutOfStoreSymlink "${home}/.claude/CLAUDE.md";

  skills = pkgs.runCommandLocal "agent-skills" { } ''
    mkdir $out
    cp -r ${./skills}/. $out/
    cp -r ${inputs.nixos-pi4 + "/skills"}/. $out/
    cp -r ${inputs.cloudflare-skills + "/skills"}/. $out/
    chmod u+w $out/returns
    ln -s ${pkgs.playwright-driver} $out/returns/playwright-core
  '';

  # The shared skills, the MCP servers as a plugin, and the two folders that
  # Claude Code writes.
  claudeSkills = pkgs.runCommandLocal "claude-skills" { } ''
    mkdir -p $out/agents/.claude-plugin
    ln -s ${skills}/* $out/
    ln -s ${home}/.local/state/claude-skills/synced $out/synced
    ln -s ${home}/.local/state/claude-skills/trash $out/.trash
    echo '{ "name": "agents" }' > $out/agents/.claude-plugin/plugin.json
    ln -s ${config.xdg.configFile."mcp/mcp.json".source} $out/agents/.mcp.json
  '';
in
{
  home.file = {
    ".agents/skills".source = skills;
    ".claude/skills".source = claudeSkills;
    ".codex/AGENTS.md".source = instructions;
    ".gemini/GEMINI.md".source = instructions;
    ".gemini/config/skills".source = skills;
  };

  # Programs that the skills call.
  home.packages = with pkgs; [
    cf
    chromium
    diff-review
    difit
    imagemagick
    nodejs
    plannotator
    playwright-driver
  ];

  programs = {
    antigravity-cli = {
      enable = true;
      enableMcpIntegration = true;
      mutableSettings = true;
      package = null; # features/dev installs a wrapped one
    };
    codex = {
      enable = true;
      enableMcpIntegration = true;
      mutableSettings = true;
      package = null; # features/dev installs it
    };
    mcp = {
      enable = true;
      servers = {
        cloudflare.url = "https://mcp.cloudflare.com/mcp";
        context7.url = "https://mcp.context7.com/mcp";
        nixos.command = "${pkgs.mcp-nixos}/bin/mcp-nixos";
        playwright = {
          args = [ "--headless" ];
          command = "${pkgs.playwright-mcp}/bin/playwright-mcp";
        };
      };
    };
    opencode.enableMcpIntegration = true;
  };

  systemd.user.tmpfiles.rules = [
    "d %h/.local/state/claude-skills/synced"
    "d %h/.local/state/claude-skills/trash"
  ];
}
