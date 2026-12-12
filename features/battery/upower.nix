# Shared single-threaded UPower D-Bus query helper (replaces the upower CLI,
# whose libupower-glib exit()-vs-gdbus race aborts on heap teardown).
{ pkgs }:
let
  upowerParse = pkgs.writeShellScript "upower-parse" ''
    export JQ="${pkgs.jq}/bin/jq"
    ${builtins.readFile ./upower-parse.sh}
  '';
in
{
  inherit upowerParse;
  upowerBattery = pkgs.writeShellScript "upower-battery" ''
    set -euo pipefail
    busctl="${pkgs.systemd}/bin/busctl"
    jq="${pkgs.jq}/bin/jq"
    bat=$("$busctl" --json=short call org.freedesktop.UPower /org/freedesktop/UPower \
      org.freedesktop.UPower EnumerateDevices 2>/dev/null \
      | "$jq" -r '.data[0][] | select(test("battery|BAT"; "i"))' | ${pkgs.coreutils}/bin/head -n 1)
    [ -n "$bat" ] || exit 0
    "$busctl" --json=short call org.freedesktop.UPower "$bat" \
      org.freedesktop.DBus.Properties GetAll s org.freedesktop.UPower.Device 2>/dev/null \
      | ${upowerParse}
  '';
}
