# For virtualization

{
  pkgs,
  user,
  ...
}:

{
  environment.systemPackages = with pkgs; [
    usbredir
    podman
    virglrenderer
    mesa
  ];
  # kvm-intel / kvm-amd are declared per host in hardware-configuration.nix.
  hardware.graphics = {
    enable = true;
  };
  hardware.uinput.enable = true;
  networking.firewall.trustedInterfaces = [ "virbr0" ];
  programs.virt-manager.enable = true;
  users.groups.libvirtd.members = [ user ];
  users.users.${user}.extraGroups = [ "libvirtd" ];
  virtualisation.libvirtd = {
    enable = true;
    qemu = {
      package = pkgs.qemu_kvm;
      swtpm.enable = true;
      verbatimConfig = ''
        cputype = "host-passthrough"
      '';
      vhostUserPackages = [ pkgs.virtiofsd ];
    };
  };
  virtualisation.podman.defaultNetwork.settings.dns_enabled = true;
  virtualisation.podman.dockerCompat = true;
  virtualisation.podman.enable = true;
  virtualisation.podman.extraPackages = [ pkgs.udisks2 ];
  # Authorize per-device USB ACLs through SPICE's polkit-checked helper.
  virtualisation.spiceUSBRedirection.enable = true;
}
