{
  config,
  lib,
  pkgs,
  ...
}:

let
  rootDevice = config.fileSystems."/".device;
  swapfile = "/swap/swapfile";
  # Physical page offset from `btrfs inspect-internal map-swapfile -r`; changes if the file is recreated.
  resumeOffset = "38036431";
  webcamPort = pkgs.writeShellScript "webcam-port" (builtins.readFile ./webcam-port.sh);
  webcamPortsFile = "/run/webcam-ports";
in
{
  boot.kernelParams = [ "resume_offset=${resumeOffset}" ];
  # Hibernate resume from the swapfile: the Btrfs device plus the file's offset.
  boot.resumeDevice = rootDevice;
  # 32 GiB swapfile in its own Btrfs subvolume, kept out of snapshotted subvolumes.
  fileSystems."/swap" = {
    device = rootDevice;
    fsType = "btrfs";
    options = [
      "subvol=@swap"
      "noatime"
    ];
  };
  # The webcam drops off USB on s2idle entry and the disconnect wakes the
  # system at once; its port stays powered off while asleep.
  powerManagement.powerDownCommands = ''
    ${webcamPort} > ${webcamPortsFile}
    while read -r port; do echo 1 > "$port/disable"; done < ${webcamPortsFile}
  '';
  # No `exec`: the generated script is `set -e` and every step must run on
  # every resume.
  powerManagement.resumeCommands = ''
    if [ -f ${webcamPortsFile} ]; then
      while read -r port; do echo 0 > "$port/disable" || true; done < ${webcamPortsFile}
    fi
    ${pkgs.systemd}/bin/systemctl try-restart dnscrypt-proxy.service
    ${pkgs.systemd}/bin/systemctl try-restart NetworkManager.service
  '';
  # Lid closed on AC locks instead of suspending, so builds/downloads keep running.
  services.logind.settings.Login.HandleLidSwitchExternalPower = "lock";
  # Host lookups block while the network is down after a resume. Eight workers
  # all block, and then fprintd waits for its user lookup.
  systemd.services.nscd.environment.NSNCD_WORKER_COUNT = "64";
  # USB hubs, root hubs included, may wake the system: a dock plugged in during sleep, or a key on a docked keyboard.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{bDeviceClass}=="09", ATTR{power/wakeup}="enabled"
  '';
  # Battery: firmware low-power profile and deepest PCIe link power (measured
  # 8.3 W -> 6.9 W idle), plus xe GPU RPn min_freq (100 MHz) and 1200 MHz cap
  # on SAV (measured 4.85 W -> 4.25 W quiet idle). AC enables performance
  # governor, HWP dynamic boost, and ASPM performance (+7% multi-core).
  services.thermald.enable = true;
  services.tlp.settings = {
    # Battery saver: passive intel_pstate + schedutil enables energy-aware scheduling.
    CPU_DRIVER_OPMODE_ON_AC = "active";
    CPU_DRIVER_OPMODE_ON_BAT = "active";
    CPU_DRIVER_OPMODE_ON_SAV = "passive";
    CPU_HWP_DYN_BOOST_ON_AC = 1;
    CPU_SCALING_GOVERNOR_ON_AC = lib.mkForce "performance";
    CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
    CPU_SCALING_GOVERNOR_ON_SAV = "schedutil";
    INTEL_GPU_MAX_FREQ_ON_AC = 2500;
    INTEL_GPU_MAX_FREQ_ON_BAT = 2500;
    INTEL_GPU_MAX_FREQ_ON_SAV = 1200;
    INTEL_GPU_MIN_FREQ_ON_AC = 900;
    INTEL_GPU_MIN_FREQ_ON_BAT = 900;
    INTEL_GPU_MIN_FREQ_ON_SAV = 100;
    PCIE_ASPM_ON_AC = "performance";
    PCIE_ASPM_ON_BAT = "powersupersave";
    PCIE_ASPM_ON_SAV = "powersupersave";
    PLATFORM_PROFILE_ON_AC = "performance";
    PLATFORM_PROFILE_ON_BAT = "low-power";
    PLATFORM_PROFILE_ON_SAV = "low-power";
    TLP_PROFILE_AC = "PRF";
    TLP_PROFILE_BAT = "SAV";
  };
  swapDevices = lib.mkForce [
    {
      device = swapfile;
      size = 32 * 1024;
    }
  ];
  # Power off via ACPI S5 after writing the hibernate image; ACPI S4 wakes up immediately.
  systemd.sleep.settings.Sleep.HibernateMode = "shutdown";
  # Fail visibly if the swapfile moved, since resume would then miss the image.
  systemd.services.swapfile-resume-offset-check = {
    after = [ "swap.target" ];
    description = "Check the swapfile's hibernate resume offset";
    script = ''
      actual=$(${pkgs.btrfs-progs}/bin/btrfs inspect-internal map-swapfile -r ${swapfile})
      if [ "$actual" != ${resumeOffset} ]; then
        echo "swapfile resume offset is $actual, configured ${resumeOffset}; update resumeOffset" >&2
        exit 1
      fi
    '';
    serviceConfig.Type = "oneshot";
    wantedBy = [ "multi-user.target" ];
  };
}
