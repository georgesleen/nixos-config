# Bitwarden desktop app + rbw/fuzzel quick-picker (Mod3+d "Bitwarden Picker" or Super+b).
{ pkgs, ... }:
{
  home.packages = with pkgs; [
    bitwarden-desktop
    rofi-rbw-wayland
  ];

  programs.rbw = {
    enable = true;
    settings = {
      email = "gsleen@gmail.com";
      lock_timeout = 3600;
      pinentry = pkgs.pinentry-gnome3;
    };
  };

  xdg.configFile."rofi-rbw.rc".text = ''
    selector = fuzzel
    clipboarder = wl-copy
    typer = wtype
    action = copy
    clear-after = 30
  '';

  xdg.desktopEntries.bitwarden-picker = {
    name = "Bitwarden Picker";
    genericName = "Password Picker";
    comment = "Fuzzy-search Bitwarden logins and copy to clipboard (rbw)";
    exec = "${pkgs.rofi-rbw-wayland}/bin/rofi-rbw";
    icon = "bitwarden";
    terminal = false;
    categories = [ "Utility" ];
  };

  wayland.windowManager.sway.config.keybindings = {
    "Mod4+b" = "exec ${pkgs.rofi-rbw-wayland}/bin/rofi-rbw";
  };
}
