# opencode

## Overview

OpenCode is a coding agent in the terminal. Here it uses only the models of the local llama-server. The model list comes from `features/llama-cpp/models.nix`, so a model added there appears in OpenCode after a switch. `enabled_providers` hides every cloud provider, because OpenCode otherwise falls back to one when the configured model is unavailable. The `websearch` and `webfetch` tools still reach the internet.

Skills and MCP servers come from `features/agents`. OpenCode reads `~/.claude/CLAUDE.md` without configuration. In a directory that has an `AGENTS.md`, it ignores the `CLAUDE.md` beside it.

## Permissions

Everything is allowed except `rm` and `git push`, which ask. Secrets are blocked as for Claude Code:

- `secrets-guard.js` runs `features/claude/secrets-guard-match.sh` on each shell command. A `deny` rule for `shell` cannot replace it: with one present, OpenCode refuses every command that its scanner cannot parse, such as `python3 -c`.
- `permissions` denies the file tools access to decrypted secrets, `.env` files, `~/.ssh` and `~/.gnupg`.
- OpenCode matches a `grep` rule against the search pattern, not the path. The plugin therefore blocks `grep` on a `.env` file. A `grep` over a whole directory still shows a `.env` that git does not ignore.

These are guards against accidents, not a sandbox.

## Local models

- The first request carries about 12k tokens (instructions, skills and tool schemas), which llama-server must read before the first reply. It caches them until the model unloads.
- OpenCode writes a session title with the lowest variant of the session's model. The `none` variant turns thinking off, so a title takes about a second and never loads a second model. A thinking budget of 0 is not enough: E4B then writes its reasoning into the title.
- `thinking_budget_tokens` caps the thinking of each reply. Without it, Gemma 4 26B can think until the output limit instead of calling the next tool.
- MCP tools reach the model through the `execute` tool, which finds them on demand. A `deny` rule for `execute` puts every MCP schema in the prompt instead.
