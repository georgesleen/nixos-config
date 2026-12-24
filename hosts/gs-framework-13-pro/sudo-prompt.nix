# Programs that show a pending sudo command to the user.
{ pkgs }:
let
  session = ''
    export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(${pkgs.coreutils}/bin/id -u)/bus"
  '';
in
{
  # Formats a sudo command line; see the script for its modes.
  text = pkgs.writeShellScript "sudo-prompt-text" (builtins.readFile ./sudo-prompt-text.sh);

  # `show <title> <body>` opens a notification and prints its id. Runs as the desktop user.
  show = pkgs.writeShellScript "sudo-prompt-show" ''
    ${session}
    exec ${pkgs.coreutils}/bin/timeout 2 ${pkgs.libnotify}/bin/notify-send --print-id --transient \
      --expire-time=300000 --app-name=sudo --icon=dialog-password "$1" "$2"
  '';

  # `hide <id>` closes that notification. Runs as the desktop user.
  hide = pkgs.writeShellScript "sudo-prompt-hide" ''
    [ -n "$1" ] || exit 0
    ${session}
    exec ${pkgs.coreutils}/bin/timeout 2 ${pkgs.systemd}/bin/busctl --user --quiet call \
      org.freedesktop.Notifications /org/freedesktop/Notifications \
      org.freedesktop.Notifications CloseNotification u "$1"
  '';
}
