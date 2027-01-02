# agents

## Overview

One set of skills, MCP servers and global instructions for Claude Code, OpenCode, Antigravity (`agy`) and Codex. Each harness gets all of it.

| | Skills | MCP servers | Instructions |
|---|---|---|---|
| Claude Code | `~/.claude/skills` | the `agents` plugin in that folder | `~/.claude/CLAUDE.md` |
| OpenCode | `~/.claude/skills` | `opencode.json` | `~/.claude/CLAUDE.md` |
| Antigravity | `~/.gemini/config/skills` | `~/.gemini/config/mcp_config.json` | `~/.gemini/GEMINI.md` |
| Codex | `~/.agents/skills` | `~/.codex/config.toml` | `~/.codex/AGENTS.md` |

## Skills

A folder with a `SKILL.md` in `./skills` is a skill in every harness after a rebuild. This repo is public, so a personal skill goes in `skills/` of the private `nixos-pi4` repo. Commit it there, then run `nix flake update nixos-pi4`. A program that a skill calls goes in `home.packages` in `home.nix`.

The skill folders in the home directory are read-only links to the Nix store. An agent that tries to save a skill there fails, so every change goes through git.

Two harnesses write in their own folder:

- Claude Code keeps the skills that it syncs from claude.ai in `synced`, and deleted ones in `.trash`. Both link to `~/.local/state/claude-skills`.
- Codex installs its built-in skills in `~/.codex/skills/.system` and does not update them through a link. That folder stays writable, so Codex can still save a skill there.

## MCP servers

`programs.mcp.servers` is the list. Home Manager converts it for OpenCode, Antigravity and Codex. Claude Code reads it from a plugin in the skills folder, because it ignores `mcpServers` in `settings.json`.

Antigravity and Codex write to their own config file, so activation merges the servers into it. A server that is removed from the list stays in those two files until it is deleted by hand.

Playwright runs headless with a new profile each time, so it has no logins. The `returns` skill drives a visible browser for a site that needs one.

## Monthly privacy checkup

`privacy-checkup.timer` triggers daily at 10:00 (`Persistent = true`), and `privacy-checkup-gate.sh` allows one run every 30 days once `~/Documents/projects/privacy-agent` exists and NetworkManager reports `full` connectivity. The service runs `AGY_UNATTENDED=1 agy -p --mode auto` inside the repo (hard-blocking outbound Gmail sends so only read-only calls and drafts can execute), writes the summary to `~/.local/state/privacy-checkup/last-run.txt`, stamps `~/.local/state/privacy-checkup/last-success`, and sends a desktop notification via `notify-send`.
