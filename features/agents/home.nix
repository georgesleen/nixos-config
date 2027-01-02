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
  privacyRepo = "${home}/Documents/projects/privacy-agent";
  privacyStateDir = "${config.xdg.stateHome}/privacy-checkup";
  privacyStamp = "${privacyStateDir}/last-success";
  privacyLog = "${privacyStateDir}/last-run.txt";
  privacyGate = pkgs.writeShellScript "privacy-checkup-gate" (
    builtins.readFile ./privacy-checkup-gate.sh
  );
  privacyCheckup = pkgs.writeShellScript "privacy-checkup" ''
    set -euo pipefail
    export PATH="${
      pkgs.lib.makeBinPath (
        with pkgs;
        [
          bash
          coreutils
          git
          gnumake
          libnotify
          networkmanager
          python3
        ]
      )
    }:/run/wrappers/bin:/etc/profiles/per-user/${config.home.username}/bin:/run/current-system/sw/bin"

    repo_exists=no
    [ -d "${privacyRepo}" ] && repo_exists=yes
    connectivity="$(nmcli networking connectivity check 2>/dev/null || true)"
    last="$(cat "${privacyStamp}" 2>/dev/null || true)"
    decision="$(${privacyGate} "$connectivity" "$repo_exists" "$last")"
    if [ "$decision" != run ]; then
      echo "$decision"
      exit 0
    fi

    mkdir -p "${privacyStateDir}"
    cd "${privacyRepo}"
    prompt='Run the monthly digital privacy checkup in this repo following CLAUDE.md: run `make status` and `make due`; search Gmail (`gmail readonly search`) for replies, portal links, or bounces for open requests in `trackers/requests.md` and save them under `requests/<id>/`; re-check any broker in `trackers/brokers.md` whose `next_check` is due; update trackers locally and run `make check`. Never send emails, submit forms, or touch credentials (create Gmail drafts only for overdue follow-ups). Finish with a short plain-text summary of what changed and what needs George to act.'

    if AGY_UNATTENDED=1 agy -p --print-timeout 5m --mode auto "$prompt" > "${privacyLog}" 2>&1; then
      date +%s > "${privacyStamp}"
      preview="$(head -c 260 "${privacyLog}" | tr '\n' ' ')"
      notify-send --app-name "Privacy agent" "Monthly privacy checkup finished" \
        "$preview (full report: ${privacyLog})"
    else
      notify-send --app-name "Privacy agent" --urgency normal "Monthly privacy checkup failed" \
        "Check ${privacyLog} or journalctl --user -u privacy-checkup.service"
      exit 1
    fi
  '';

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

  systemd.user.services.privacy-checkup = {
    Service = {
      ExecStart = "${privacyCheckup}";
      IOSchedulingClass = "idle";
      Nice = 10;
      Type = "oneshot";
    };
    Unit.Description = "Monthly unattended privacy checkup via Antigravity CLI";
  };

  # Daily attempt; the gate lets one run through every 30 days once online.
  systemd.user.timers.privacy-checkup = {
    Install.WantedBy = [ "timers.target" ];
    Timer = {
      OnCalendar = "10:00";
      Persistent = true;
      RandomizedDelaySec = "15m";
    };
  };

  systemd.user.tmpfiles.rules = [
    "d %h/.local/state/claude-skills/synced"
    "d %h/.local/state/claude-skills/trash"
    "d %h/.local/state/privacy-checkup"
  ];
}
