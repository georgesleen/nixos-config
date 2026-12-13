# Bitwarden desktop app + rbw/fuzzel quick-picker (Super+b).
{ pkgs, ... }:
{
  home.packages = with pkgs; [
    bitwarden-desktop
    pinentry-gnome3
    rbw
    rofi-rbw-wayland
  ];

  xdg.configFile."rofi-rbw.rc".text = ''
    selector = fuzzel
    clipboarder = wl-copy
    typer = wtype
    action = copy
    clear-after = 30
  '';

  wayland.windowManager.sway.config.keybindings = {
    "Mod4+b" = "exec ${pkgs.rofi-rbw-wayland}/bin/rofi-rbw";
  };
}
