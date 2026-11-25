# iPhone USB tethering: usbmuxd, a NetworkManager profile, and a health check.
# See NOTES.md.

{ lib, pkgs, ... }:

let
  # The usbmux-capable iPhone and iPad products, as in usbmuxd's udev rule.
  product = "5ac/12[9a][0-9a-f]/*|5ac/190[1-5]/*";
in
{
  environment.systemPackages = [ pkgs.libimobiledevice ];
  services.usbmuxd.enable = true;
  systemd.services.usbmuxd.serviceConfig = {
    KillMode = "mixed";
    TimeoutStopSec = "10s";
  };

  # Ranks below Ethernet and Wi-Fi and adds no IPv6 default route.
  networking.networkmanager.ensureProfiles.profiles.iphone-usb = {
    connection = {
      id = "iphone-usb";
      type = "ethernet";
      autoconnect-priority = 10;
      # NMMetered: 1 is yes.
      metered = 1;
    };
    match.driver = "ipheth";
    ipv4 = {
      method = "auto";
      route-metric = 700;
    };
    ipv6 = {
      method = "auto";
      never-default = true;
    };
  };

  services.udev.extraRules = ''
    SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ENV{PRODUCT}=="${product}", ACTION=="add", ENV{SYSTEMD_WANTS}+="usbmuxd-health.service"
  '';
  systemd.services.usbmuxd-health = {
    description = "Restart usbmuxd when it does not list an attached iPhone";
    after = [ "usbmuxd.service" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = lib.getExe (
        pkgs.writeShellApplication {
          name = "usbmuxd-health";
          runtimeInputs = with pkgs; [
            bash
            coreutils
            elfutils
            gnugrep
            libimobiledevice
            procps
            systemd
          ];
          text = "decide=${./usbmuxd-health.sh}\n" + builtins.readFile ./usbmuxd-health-run.sh;
        }
      );
    };
  };
}
