# dev

## Workarounds

- `default.nix` `antigravityCli` (suite `agy-sudo`): Antigravity's `run_command` allocates a PTY (`/dev/pts/0`), so plain `sudo` prompts the hidden terminal instead of falling back to `/etc/sudo.conf`'s GTK askpass dialog (unlike Claude Code's ttyless Bash tool). Wrapping `agy` with a `PATH`-prepended `sudo` shim (`agy-sudo.sh`) injects `-A` when `ANTIGRAVITY_AGENT` is set and an askpass is configured, while respecting `-n`/`-A`/`-V` and leaving normal terminal `sudo` untouched.
