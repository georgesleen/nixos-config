# Interactive Wayland desktop on a portable machine.

{
  inputs,
  pkgs,
  user,
  ...
}:

{
  environment.systemPackages = with pkgs; [
    brightnessctl
    iw
  ];
  # Pulls in the private repo's state-pull job, which runs on the laptop.
  home-manager.users.${user}.imports = [ (inputs.nixos-pi4 + "/features/state-backup/home.nix") ];
  imports = [
    ./base.nix
  ]
  ++ import ../lib/features.nix [
    "agents"
    "btrfs"
    "audio"
    "firefox"
    "fonts"
    "sway"
    "sway-extras"
    "dev"
    "lsp"
    "dns"
    "firmware"
    "laptop-power"
    "memory"
    "steam"
    "keychron"
    "known-good-boot"
    "flipper-zero"
    "gpib"
    "iphone-tether"
    "home-backup"
    "taildrop"
    "usb-microscope"
    "user-packages"
    "virtualization"
    "waveforms"
    "bashrc-desktop"
    "battery"
    "bitwarden"
    "claude"
    "darkman"
    "dconf"
    "fuzzel"
    "gtk"
    "kitty"
    "librepods"
    "swaync"
    "wluma"
    "wlsunset"
    "updates"
    "swayidle"
    "udiskie"
    "vscode"
    "wallpaper"
    "waybar"
    "yazi"
    "yazi-sidebar"
    "xresources"
    "way-displays"
  ];
  # Lid switch accessible to way-displays through libinput.
  services.udev.extraRules = ''
    SUBSYSTEM=="input", KERNEL=="event*", ATTRS{name}=="Lid Switch", MODE="0660", GROUP="plugdev"
  '';
}
