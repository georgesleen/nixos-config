# System-level Sway/Wayland configuration

{ lib, pkgs, ... }:

{
  environment.sessionVariables = {
    # Route GTK and Qt file choosers through xdg-desktop-portal-gtk for one uniform picker.
    GTK_USE_PORTAL = "1";
    MOZ_ENABLE_WAYLAND = "1";
    NIXOS_OZONE_WL = "1";
    QT_QPA_PLATFORMTHEME = "xdgdesktopportal";
  };
  environment.systemPackages = with pkgs; [
    grim
    slurp
    wl-clipboard
    swayidle
    i3blocks
    libnotify
  ];
  programs.hyprlock = {
    enable = true;
    package = import ../../pkgs/hyprlock { inherit pkgs; };
  };
  # programs.hyprlock forces hypridle on, which drags in Hyprland; swayidle drives locking.
  services.hypridle.enable = lib.mkForce false;
  programs.sway = {
    enable = true;
    extraPackages = with pkgs; [ swaybg ];
  };
  # Keep the Wayland socket reachable from GUI apps run under sudo.
  security.sudo.extraConfig = ''
    Defaults env_keep += "WAYLAND_DISPLAY XDG_RUNTIME_DIR"
  '';
  # Native fingerprint authentication runs alongside password-only PAM.
  security.pam.services.hyprlock.fprintAuth = false;
  xdg.portal = {
    enable = true;
    wlr = {
      enable = true;
      # xdpw 0.9+ skips slurp when a browser asks for window sharing, and the
      # user unit's PATH lacks Home Manager's fuzzel.
      settings.screencast = {
        chooser_type = "dmenu";
        chooser_cmd = "${pkgs.fuzzel}/bin/fuzzel -d -l 10 -p 'Select a source to share: '";
      };
    };
  };
}
