# way-displays

## Design

way-displays arranges outputs, applies scales and disables `eDP*` while the lid
is shut. Workspace placement is sway's own: a new workspace opens on the
focused output, an unplugged output's workspaces move to a remaining one, and
sway moves them back when that output returns. Nothing here pins groups to
screens. The only static rule is `workspace 11 output eDP-1`.

`display-events.service` runs `display-heal` after each burst of sway `output`
IPC events. It drops the picker overrides once no external is connected
(`display-mode.sh heal`), stops a mirror that lost a side, renames stray
workspaces (`stray-workspace.sh`) and restarts `wallpaper-refresh.service`.

`make smoke-displays` drives every picker choice and an unplug against the live
session on a `swaymsg create_output` headless output. Run it after any change
here: the fixture suites only check the decision scripts, never sway itself.

## Workarounds

- `home.nix` picker lid check globs `/proc/acpi/button/lid/*/state`: the Framework's lid is `LID0`, the T480s's was `LID`.
- `home.nix` `display-events`: heal runs inline after a 0.3 s quiet period, not as a oneshot unit. `systemctl start` on a oneshot that is already running joins that job, so an unplug event during a run never got its own run, and "External only" then unplug left every output off.
- `home.nix` `display-events`: way-displays' `CALLBACK_CMD` cannot drive heal: it fires only after way-displays applies a change, never on a departure or on an arrival where sway re-applies its stored output state. awww resets a re-added output to black, hence the wallpaper restart.
- `display-mode.sh heal`: picker choices are runtime way-displays overrides (`-s DISABLED`) that outlive the external they were chosen for. With no external connected, heal drops both.
- `stray-workspace.sh`: sway names the first workspace of an output that has nothing to restore after the first unused number, usually `1`, which is in no swaysome group. Heal renames it to slot 1 of the first free group.
- sway `workspace <name> output <outputs>` appends to the assignment and never replaces it (`sway/commands/workspace.c`), and the first listed output that exists wins. A runtime re-assignment cannot move a workspace's default output.
- `home.nix` Duplicate: sway has no output mirroring, so the picker runs `wl-mirror --fullscreen-output <ext> eDP-1` as the transient user unit `display-mirror`. sway maps a client that asks for fullscreen on an output onto that output's active workspace, or onto the focused workspace if the output is not enabled yet, so `mirrorStart` waits for both outputs, shows `0:mirror` on the external, then starts wl-mirror. It then moves the external's other workspaces to the panel and maps pointers and touchpads to the panel. The unit's `ExecStopPost` (`mirrorStop`) undoes all three, so every way the mirror ends (picker, unplug, crash) cleans up. `0:mirror` is numbered 0 because swaysome aborts on the `-1` sway reports for a bare name.
