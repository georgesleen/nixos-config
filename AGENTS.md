@[CLAUDE.md](CLAUDE.md)

## Antigravity Notes

- `sudo` fails inside the default sandbox (`no_new_privs` blocks setuid binaries) and requires `BypassSandbox: true`.
- `run_command` allocates a PTY; `features/dev/agy-sudo.sh` wraps `sudo` under `agy` to inject `-A` so `/etc/sudo.conf`'s GTK askpass dialog opens automatically (pass `sudo -A` explicitly if running an unwrapped `agy`).
- Include the model name in the `Co-Authored-By` trailer (e.g. `Co-Authored-By: Gemini 4 Neon <noreply@google.com>`), not just `Antigravity`.
