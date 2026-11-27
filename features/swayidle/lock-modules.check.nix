# lock-modules.nix: the lock screen keeps polled and adapted modules and drops
# streams and the tray, which would block lock preparation.
{ pkgs }:
let
  got = import ./lock-modules.nix {
    modules-right = [
      "network"
      "custom/cpu"
      "clock"
      "custom/notification"
      "power-profiles-daemon"
      "tray"
    ];
    "custom/cpu" = {
      exec = "cpu";
      interval = 10;
    };
    "custom/notification".exec = "swaync-client --subscribe-waybar";
  };
  want = [
    "network"
    "custom/cpu"
    "clock"
    "power-profiles-daemon"
  ];
in
pkgs.runCommand "check-lock-modules" { } (
  if got == want then "touch $out" else "echo 'lock-modules: got ${builtins.toJSON got}' >&2; exit 1"
)
