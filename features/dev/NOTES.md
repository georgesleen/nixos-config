# dev

## agySettings (home.nix)

Merges Nix-owned keys into `~/.gemini/antigravity-cli/settings.json` via `jq` so keys set interactively in `/config` remain writable. Pins `historySize = -1` to disable the default 2000-entry prompt input history trim on exit. Saved conversations in `~/.gemini/antigravity-cli/conversations` need no setting: since `antigravity-cli` 1.5.15, `agy` retains all saved conversations indefinitely by default (previously it pruned beyond the 500 most recent at startup), and only deletes them on manual `agy conversations clean`.

## Workarounds

- `default.nix` `antigravityCli` (suite `agy-sudo`): Antigravity's `run_command` allocates a PTY (`/dev/pts/0`), so plain `sudo` prompts the hidden terminal instead of falling back to `/etc/sudo.conf`'s GTK askpass dialog (unlike Claude Code's ttyless Bash tool). Wrapping `agy` with a `PATH`-prepended `sudo` shim (`agy-sudo.sh`) injects `-A` when `ANTIGRAVITY_AGENT` is set and an askpass is configured, while respecting `-n`/`-A`/`-V` and leaving normal terminal `sudo` untouched.
