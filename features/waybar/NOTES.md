# waybar

## Overview (home.nix)

Status bar. Native waybar modules cover network and the SNI tray (swaybar rendered tray icons as blobs). Audio uses wpctl for device tooltips. Blocks with deliberate custom logic stay shell scripts: battery counts down to the hibernate target not 0% (see battery-thresholds.nix), gpu reads Intel RC6, npu reads the intel_vpu busy-time counter (through gpu-busy.sh, as idle = wall time minus busy time; hidden without an NPU), cpu shows freq+temp, memory uses binary GiB, disk aggregates all real filesystems, brightness via brightnessctl (waybar's native backlight module renders nothing here). Native modules also cover the power profile (tlp-pd's power-profiles-daemon D-Bus API); clicking the pill cycles profiles. Palette and compact geometry are shared with the lock-screen status bar.


## Overview (waybar-themes.nix)

Status colourways. `status-style.nix` selects one palette for Waybar and the lock-screen bar.

Slots are named for what they mean, not for a hue, because a monochrome theme has to be able to say "cpu and gpu are the same colour as everything else" without lying about it:

```
bg / bgAlpha       window background and its opacity
pill / pillAlpha   status-block background and its opacity
fg                 default text: clock, focused workspace
muted              unfocused workspaces, "n/a" fallbacks
accent             focused-workspace underline
urgent             urgent workspace
network audio brightness cpu gpu memory disk power battery
                   each module's normal colour
load / loadHigh    cpu or gpu at 50-80% / >=80%
batCharge          battery while charging
batLow / batCrit   battery under 20% / under 10%
```

## lavender-mono (waybar-themes.nix)

The muted one: every reading is the same light lavender over a violet-black, so the bar is one even band of text and the only variation is information. White means a state worth noticing but not a problem (charging, cpu or gpu pinned over 80%); amber and rose are battery trouble only. Mid-range load (50-80%) stays lavender, so ordinary work never lights up.

## Workarounds

- `home.nix` gpuBlock reads `device/tile0/gt0/gtidle/idle_residency_ms` and `freq0/act_freq` when the i915 `gt/gt0` files are absent; the Arc B390 runs on `xe`, which has no `rc6_residency_ms`. gt0 is render, gt1 is media.
- `home.nix` single `mainBar` on every output: 11.5 px text, tight pills and compact CPU/GPU/Wi-Fi labels. A 13 px bar clipped the clock's AM/PM and the tray on the 1440-px-wide logical eDP-1 panel, so the compact layout is used everywhere rather than switching per output.
- `sway/workspaces` title events: 0.15 requested and re-rendered the full sway tree on every window event, including title changes, and a local patch skipped those. 0.16 moved event handling into `Ipc::handleEvents`, which drains every queued event and then sends one `GET_TREE`, with at most one tree queued, so the patch no longer applies and was dropped. An isolated title change still costs one tree query; re-measure Waybar CPU against a retitling terminal before restoring a filter.
- `home.nix` polling budget: CPU/GPU sysfs reads use shell builtins instead of a `cat` per file, and GPU model discovery is cached per login. Per-run timing was 77 to 18 ms CPU and 62 to 19 ms GPU. Brightness polls at 60 s plus signal 9, audio at 30 s plus signal 8/click/scroll, CPU/GPU at 10 s and watts at 30 s. Audio keeps one PipeWire snapshot but formats both nodes/volumes in one jq invocation (eight external commands to four); measured CPU per refresh on power-saver was 122 to 80 ms with identical JSON. The earlier interval A/B double-counted child CPU and produced zero battery watts on AC; its aggregate CPU/power figures are invalid.
- `home.nix` bar: network shows SSID, CPU load/cores and GPU busy; RAM and disk show used/total in binary GiB/TiB, converted from bytes rather than relabelled. CPU hover reads `/proc/cpuinfo` model name; GPU identity comes from `lspci` at the sampled DRM card's PCI device, never a fixed card number. GPU utilization uses render-GT idle residency (i915 RC6 or xe gtidle); `coretemp` is CPU temperature, not a GPU sensor. Brightness uses `brightnessctl --class=backlight` so unreadable LEDs are not enumerated; hover includes backlight device/raw/max, keyboard backlights and available IIO lux. Audio uses `wpctl` plus one `pw-dump` for default output/input descriptions, node nicknames, available ALSA mixer/product names and volumes, JSON/Pango-escaped tooltips, and signal 8 from sway's volume/mic keys. Native network stays event-driven; only the Framework host's Wi-Fi tooltip names its verified Intel Wi-Fi 7 BE211 320MHz adapter. Memory is a custom block reading `/proc/meminfo` so one hover exposes used/available/total RAM and swap. Disk hover lists each deduplicated filesystem's used/total/available space, not physical drive capacity, plus models from `lsblk`'s inverse dependency tree including physical ancestors of encrypted volumes. Battery hover includes UPower vendor/model, Wh, health and time estimates plus readable sysfs cycles/thresholds; the inline discharge timer still targets the hibernate threshold. Watts hover includes readable DMI product name, battery state and actual firmware profile, CPU EPP/turbo, PCIe ASPM and readable GPU power policies for DRM cards, not connectors. No hardware serials are queried. The profile pill stays native and event-driven with click-to-cycle; its API exposes profile/driver only, so its tooltip points to watts for hardware policy details.
- `home.nix` workspace strip (suite `workspace-strip`): `custom/workspaces` replaces `sway/workspaces`, because the native module draws one button per workspace and cannot collapse a group. The group of the visible workspace on the bar's output (`WAYBAR_OUTPUT_NAME`) expands to its slots and other groups collapse to their number, like Firefox tab groups. Names come from the `sway-groups` state files (features/sway). It redraws on every sway workspace and tick event; `restart-interval` reruns it when a sway restart ends the subscription. A custom module has one click handler, so slots are not clickable; scrolling cycles workspaces on the focused output.
- `home.nix` diskBlock: passes `-l`, excludes `fuse.gvfsd-fuse` and `fuse.portal`, wraps `df` with `|| true`, and filters to positive numeric rows. A stale/disconnected GVFS FUSE mount (`~/.gvfs: Connection refused` after a `gvfs-daemon.service` restart) makes `df` exit 1 even after printing the real filesystems, which under `set -euo pipefail` aborted the script with empty output and caused Waybar to hide the disk pill.
- `home.nix` `waybar-heal.service` (suite `bar-health`): on resume/hotplug (especially while `hyprlock` holds `ext-session-lock-v1`), `gtk-layer-shell` can hit its 1 s `Timed out waiting for initial .configure` limit and leave Waybar alive (`active (running)`) with an unmapped surface and no exclusive zone on the new output. `bar-health.sh` flags any active, powered-on output whose visible workspace spans the full output rect; `waybar-heal.service` is triggered non-blockingly from `display-heal`, `dpmsOnCmd`, and `screen-lock.service` `ExecStopPost`, skips while locked, waits 2 s past `gtk-layer-shell`'s timeout so normal output arrivals never false-trigger, and restarts `waybar.service` only if an output is still missing its bar. `SuccessExitStatus = "SIGTERM"` keeps back-to-back `restart --no-block` triggers from logging a spurious failure.
- `home.nix` `powerBlock` / `batteryBlock` (suite `upower-parse`): query `org.freedesktop.UPower` over D-Bus via single-threaded `busctl --json=short` instead of the `upower` CLI. The `upower` CLI (`libupower-glib`) calls `exit()` from `main` while its `gdbus` worker thread is still running, racing with glibc `_IO_cleanup`/heap teardown and aborting with `free(): invalid pointer` / `malloc(): unsorted double linked list corrupted` several times a day.
- `home.nix` `custom/airplane` (suite `airplane`): event-driven `rfkill event` watcher (zero polling) that stays hidden while Wi-Fi is unblocked, shows `󰀝` when Wi-Fi and Bluetooth are blocked, or `󰀝 󰂯` when Bluetooth is re-enabled inside airplane mode (iOS-style); clicking opens a `fuzzel` menu to unblock all or toggle Wi-Fi/Bluetooth individually via `rfkill`.

## clock

The native module again since 2026-11-18. Until 2026-11-01 it was a custom
glibc `date` block: libstdc++'s `std::chrono` tzdb dropped the DST offset on
Vancouver's 2026 zone line (a literal-amount rule), so waybar read an hour
behind. From 2026-11-01 the zone is the rule-less `-7 - MST` line (tzdata
2026e), which libstdc++ reads correctly.
