{ ... }:

{
  dconf.enable = true;

  dconf.settings = {
    "org/virt-manager/virt-manager/connections" = {
      autoconnect = [
        "qemu:///system"
      ];
      uris = [
        "qemu:///system"
      ];
    };
    "org/virt-manager/virt-manager/console" = {
      auto-redirect = false;
      resize-guest = 1;
    };
  };
}
