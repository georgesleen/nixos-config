# battery

## Overview (battery-thresholds.nix)

Battery percentage thresholds shared by the notify/hibernate service (battery.nix) and the Waybar battery readout (features/waybar/home.nix). criticalPct is the hibernate target — the battery time estimate counts down to it rather than to 0%.

## Workarounds

- `home.nix` `battery-notify` (suite `upower-parse`): queries `org.freedesktop.UPower` via single-threaded `busctl --json=short` instead of the `upower` CLI to avoid `libupower-glib`'s `exit()`-vs-`gdbus` heap corruption aborts.
