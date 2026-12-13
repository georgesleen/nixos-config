# wallpaper

## Workarounds

- `home.nix`: nixpkgs renamed `swww` to `awww` (`pkgs.awww`; binaries `awww-daemon` / `awww img`).
- `home.nix` `awww-daemon --no-cache`: `awww` caches only resize mode, filter and image path (`~/.cache/awww/<ver>/<output>`), dropping `--fill-color`. On login its built-in cache restore raced `wallpaper-refresh.service` (restarted after `way-displays` changes `eDP-1` from scale 2 to 1.75) and overwrote the colour-matched letterbox padding with black bars. `darkman` and `display-heal` already trigger `wallpaper-refresh.service` on login and display changes, so the daemon cache is redundant.
