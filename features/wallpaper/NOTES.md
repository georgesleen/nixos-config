# wallpaper

## Workarounds

- `home.nix`: nixpkgs renamed `swww` to `awww` (`pkgs.awww`; binaries `awww-daemon` / `awww img`).
- `home.nix` `awww-daemon --no-cache`: `awww` caches only resize mode, filter and image path (`~/.cache/awww/<ver>/<output>`), dropping `--fill-color`. On login its built-in cache restore raced `wallpaper-refresh.service` (restarted after `way-displays` changes `eDP-1` from scale 2 to 1.75) and overwrote the colour-matched letterbox padding with black bars. `awww-daemon.service` triggers `wallpaper-refresh.service` in `ExecStartPost` (so starts and restarts repaint without waiting for `darkman` or `display-heal`, because systemd does not re-enqueue `Wants=` on auto-restart) and sets `Restart = "always"` so a clean exit such as `awww kill` recovers automatically.
