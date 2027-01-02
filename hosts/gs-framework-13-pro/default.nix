{
  config,
  inputs,
  pkgs,
  user,
  ...
}:
let
  sudoPasswordTimeout = "5m";
  sudoPrompt = import ./sudo-prompt.nix { inherit pkgs; };
  # GTK password dialog and notification for sudo without a controlling terminal; both show the command.
  sudoAskpass = pkgs.writeShellScript "gtk-sudo-askpass" ''
    # sway's portal config disables Inhibit, which GTK 4 probes and warns about.
    export GDK_DEBUG=no-portals
    # Restore XDG_RUNTIME_DIR when a caller strips it so Wayland zenity can connect.
    export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(${pkgs.coreutils}/bin/id -u)}"
    text=$(${sudoPrompt.text} dialog "''${1-}" </proc/$PPID/cmdline)
    body=$(${sudoPrompt.text} notification '?' </proc/$PPID/cmdline)
    notification=$(${sudoPrompt.show} "Enter the password to run as root" "$body")
    trap '${sudoPrompt.hide} "$notification" >/dev/null' EXIT
    ${pkgs.coreutils}/bin/timeout --foreground ${sudoPasswordTimeout} ${pkgs.zenity}/bin/zenity --entry --hide-text --title="sudo authentication" --text="$text" </dev/null
  '';
  garbageCollect = pkgs.writeShellScriptBin "nix-clean" ''
    if [ "$#" -eq 0 ]; then
      set -- --delete-old
    fi
    exec ${config.nix.package}/bin/nix-collect-garbage "$@"
  '';
  regreetBackground =
    pkgs.runCommand "regreet-wallpaper.png" { nativeBuildInputs = [ pkgs.librsvg ]; }
      ''
        rsvg-convert -w 3840 -h 2160 "${../../assets/wallpapers/scalable-dark-linux.svg}" -o "$out"
      '';
  regreetSwayConfig = pkgs.writeText "regreet-sway-config" ''
    output eDP-1 scale 1.75
    input type:keyboard {
      xkb_layout us
      xkb_options caps:escape
    }
    input type:touchpad {
      tap enabled
      natural_scroll enabled
    }
    exec "${pkgs.regreet}/bin/regreet; ${pkgs.sway}/bin/swaymsg exit"
  '';
in
{
  # NVMe sits behind Intel VMD when the BIOS enables it; without this the
  # initrd never sees the root disk.
  boot.initrd.availableKernelModules = [ "vmd" ];
  # Strict per-interface ARP so the wired dock and wifi can share the home /24
  # without ARP flux stalling the Moonlight stream to the win11 VM.
  boot.kernel.sysctl = {
    "net.ipv4.conf.all.arp_announce" = 2;
    "net.ipv4.conf.all.arp_ignore" = 1;
    "net.ipv4.conf.default.arp_announce" = 2;
    "net.ipv4.conf.default.arp_ignore" = 1;
  };
  boot.kernelPackages = pkgs.linuxPackages_latest;
  boot.kernelParams = [
    # xe takes over the console after vconsole setup and resets its font to the
    # kernel's 16x32 default, so the size must be set in the kernel.
    "fbcon=font:VGA8x16"
    # Limits the TTM pool to 512 MiB. Pooled pages count as used in Vulkan's free
    # memory, so llama.cpp would otherwise split later model loads onto the CPU.
    "ttm.page_pool_size=131072"
  ];
  # This host starts with no NVRAM boot entry, so the first boot comes up via
  # the firmware's removable-media fallback `\EFI\BOOT\BOOTX64.EFI`. Run
  # `sudo NIXOS_INSTALL_BOOTLOADER=1 nixos-rebuild switch` once to write it.
  boot.loader.efi.canTouchEfiVariables = true;
  # Bootloader
  boot.loader.grub.enable = false;
  # The known-good profile provides the recovery entry independently of the
  # ordinary system profile, whose non-current generations GC removes.
  boot.loader.systemd-boot.configurationLimit = 20;
  boot.loader.systemd-boot.enable = true;
  # Compact console text for both the internal panel and docked displays.
  console = {
    earlySetup = true;
    font = "ter-v16n";
    packages = [ pkgs.terminus_font ];
  };
  # Enable libinput's top 10 mm left/middle/right softbutton strip on the haptic touchpad.
  environment.etc."libinput/local-overrides.quirks".text = ''
    [Framework Laptop 13 Pro Top Software Buttons]
    MatchBus=i2c
    MatchUdevType=touchpad
    MatchVendor=0x093A
    MatchProduct=0x1343
    AttrInputProp=+INPUT_PROP_TOPBUTTONPAD
  '';
  # Terminal sudo keeps its normal prompt; ttyless sudo uses the GTK dialog.
  environment.etc."sudo.conf".text = ''
    Path askpass ${sudoAskpass}
  '';
  # Host-specific packages
  environment.systemPackages = with pkgs; [
    gnome-network-displays
    vulkan-tools
    garbageCollect
  ];
  # Host-specific desktop options (consumed by swayidle and waybar).
  gs.desktop = {
    batteryIdle = true;
    wifiLabel = "Intel Wi-Fi 7 BE211 320MHz";
  };
  # Xe3 iGPU VA-API decode via the iHD driver. Without it the only VA backends
  # are Gallium stubs, so Firefox (desktop.nix prefs) and the Steam Remote Play
  # client fall back to CPU software decode.
  hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];
  i18n.defaultLocale = "en_CA.UTF-8";
  imports = [
    ../../roles/laptop.nix
    inputs.nixos-hardware.nixosModules.framework-intel-core-ultra-series3
    ./fingerprint-lid.nix
    ./fingerprint-wait.nix
    ./hardware-configuration.nix
    ./power.nix
    ./ttm-fix.nix
  ]
  ++ import ../../lib/features.nix [
    "llama-cpp"
    "opencode"
    "photos"
    "vms"
  ];
  hardware.sane = {
    enable = true;
    extraBackends = [ pkgs.sane-airscan ];
  };
  # Networking
  networking.hostName = "gs-framework-13-pro";
  networking.networkmanager = {
    enable = true;
    settings.connectivity = {
      interval = 300;
      response = "NetworkManager is online";
      uri = "http://nmcheck.gnome.org/check_network_status.txt";
    };
  };
  # Keep only each profile's current generation; known-good is a separate profile.
  nix.gc.options = "--delete-old";
  nix.optimise.automatic = true;
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    # seccomp filtering blocks QEMU binfmt (aarch64) syscalls.
    filter-syscalls = false;
    # Keep rooted runtime closures without their build dependency graphs.
    keep-derivations = false;
    keep-outputs = false;
    # Sign all locally-built paths so they can be pushed to trusted remote hosts.
    secret-key-files = [ "/etc/nix/signing-key.sec" ];
    # Allows running nixos-rebuild --target-host without sudo; nix-copy-closure
    # then runs as the user and uses their SSH key rather than root's.
    trusted-users = [
      "root"
      "george-sleen"
    ];
  };
  nixpkgs.config.allowUnfree = true;
  programs.dconf.enable = true;
  programs.ssh.knownHosts.gs-pi4-fizzbot = {
    extraHostNames = [ "gs-pi4-fizzbot.tail9e6fba.ts.net" ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPbq/QM8lNp2qn4Gv9EyQcM3s8NA5f96wCyHwAjhkcjI";
  };
  # greetd delegates its PAM stack to login; password login unlocks the keyring on boot.
  security.pam.services.login.enableGnomeKeyring = true;
  security.pam.services.login.fprintAuth = false;
  security.polkit.enablePkexecWrapper = true;
  # Scope sudo credential cache to parent PID so each Claude Code Bash
  # invocation (new shell, new PPID) gets no inherited cache, while interactive
  # shells still cache normally across their own sudo calls.
  security.sudo.extraConfig = ''
    Defaults timestamp_type=ppid
  '';
  # gnome-keyring as a standalone secret service (no gnome-shell needed)
  services.gnome.gnome-keyring.enable = true;
  # Display / Desktop
  services.displayManager.regreet = {
    enable = true;
    cursorTheme = {
      name = "Adwaita";
      package = pkgs.adwaita-icon-theme;
    };
    extraCss = ''
      window {
        background-color: transparent;
      }
      box.linked,
      .background {
        color: #cdcecf;
      }
      grid,
      box.vertical {
        background-color: rgba(25, 35, 48, 0.88);
        border: 1px solid rgba(180, 154, 224, 0.35);
        border-radius: 12px;
        padding: 16px;
      }
      entry {
        background-color: rgba(57, 80, 109, 0.35);
        border: 1px solid rgba(180, 154, 224, 0.45);
        border-radius: 8px;
        color: #cdcecf;
      }
      button {
        background-color: rgba(57, 80, 109, 0.45);
        border-radius: 8px;
        color: #cdcecf;
      }
      button:hover {
        background-color: rgba(180, 154, 224, 0.35);
      }
    '';
    font = {
      name = "Inter";
      package = pkgs.inter;
      size = 12;
    };
    iconTheme = {
      name = "Adwaita";
      package = pkgs.adwaita-icon-theme;
    };
    settings = {
      GTK.application_prefer_dark_theme = true;
      background = {
        fit = "Cover";
        path = "${regreetBackground}";
      };
      commands = {
        poweroff = [
          "systemctl"
          "poweroff"
        ];
        reboot = [
          "systemctl"
          "reboot"
        ];
      };
      widget.clock = {
        format = "%a %b %e  %H:%M";
        resolution = "500ms";
        timezone = "local";
      };
    };
    theme.name = "Adwaita-dark";
  };
  services.greetd = {
    enable = true;
    settings.default_session = {
      command = "${pkgs.dbus}/bin/dbus-run-session ${pkgs.sway}/bin/sway --config ${regreetSwayConfig}";
      user = "greeter";
    };
  };
  # Both USB4 domains are at security level `user`, so docks need boltd to authorize.
  services.hardware.bolt.enable = true;
  services.llama-cpp.package = pkgs.llama-cpp-vulkan;
  # Selects one B390 device rather than duplicate Vulkan ICD entries.
  systemd.services.llama-cpp.environment.GGML_VK_VISIBLE_DEVICES = "0";
  services.openssh.enable = true;
  # Services
  services.automatic-timezoned.enable = true;
  services.colord.enable = true;
  services.flatpak.enable = true;
  # CUPS discovers IPP Everywhere printers natively via Avahi; cups-browsed shadows them with broken implicitclass queues.
  services.printing = {
    enable = true;
    browsed.enable = false;
  };
  services.smartd = {
    enable = true;
    notifications.systembus-notify.enable = true;
  };
  # mDNS: network printer discovery and `.local` name resolution.
  services.avahi = {
    enable = true;
    nssmdns4 = true;
  };
  services.qemuGuest.enable = true;
  # useRoutingFeatures = "client" fixes reverse-path filtering, needed if
  # subnet routes from the gs-pi4 router are ever accepted. Route acceptance
  # itself stays manual (`tailscale set --accept-routes`), not declarative.
  services.tailscale.useRoutingFeatures = "client";
  # Keyboard — remap caps to esc on all keyboards (internal + any external).
  services.xserver.xkb = {
    layout = "us";
    options = "caps:escape";
    variant = "";
  };
  sops.age = {
    keyFile = "/var/lib/sops-nix/key.txt";
    sshKeyPaths = [ ];
  };
  sops.defaultSopsFile = ../../secrets/secrets.yaml;
  sops.secrets.cloudflare_dns_token.owner = user;
  sops.secrets.github_pat.owner = user;
  system.stateVersion = "25.11";
  # Auto-restart wpa_supplicant on crash so NM can reconnect without a reboot.
  systemd.services.wpa_supplicant.serviceConfig = {
    Restart = "on-failure";
    RestartSec = "3";
  };
  # USB permissions
  users.groups.plugdev = { };
  # User account
  users.users.${user} = {
    description = "George Sleen";
    extraGroups = [
      "networkmanager"
      "wheel"
      "plugdev"
      "dialout"
      "uucp"
      "podman"
      "scanner"
      "lp"
    ];
    isNormalUser = true;
  };
  virtualisation.oci-containers = {
    backend = "podman";
    containers.open-webui = {
      environment = {
        ANONYMIZED_TELEMETRY = "False";
        DATA_DIR = "/var/lib/open-webui/data";
        DO_NOT_TRACK = "True";
        # Seeds the first-run config only; later changes live in Admin Settings.
        ENABLE_WEB_SEARCH = "True";
        HF_HOME = "/var/lib/open-webui/hf_home";
        HOME = "/var/lib/open-webui";
        HOST = "127.0.0.1";
        ENABLE_OLLAMA_API = "False";
        OPENAI_API_BASE_URL = "http://127.0.0.1:${toString config.gs.ports.llama-cpp}/v1";
        OPENAI_API_KEY = "none";
        PORT = "18080";
        SCARF_NO_ANALYTICS = "True";
        SENTENCE_TRANSFORMERS_HOME = "/var/lib/open-webui/transformers_home";
        STATIC_DIR = "/var/lib/open-webui/static";
        TIKTOKEN_CACHE_DIR = "/var/lib/open-webui/data/cache/tiktoken";
        WEBUI_SECRET_KEY_FILE = "/app/backend/.webui_secret_key";
        WEBUI_URL = "http://localhost:18080";
        WEB_SEARCH_ENGINE = "duckduckgo";
        WHISPER_MODEL_DIR = "/var/lib/open-webui/data/cache/whisper/models";
      };
      extraOptions = [
        # Share llama-server's loopback without publishing WebUI on the LAN.
        "--network=host"
        "--cap-drop=ALL"
        "--mount=type=bind,source=/var/lib/private/open-webui/.webui_secret_key,target=/app/backend/.webui_secret_key,readonly"
        # Retain access to DynamicUser-owned state without changing its ownership.
        "--cap-add=DAC_OVERRIDE"
        "--security-opt=no-new-privileges"
      ];
      image = "ghcr.io/open-webui/open-webui:v0.12.4@sha256:a5b9e403d19154796850679c8c5d1295301cee954be8b84ddd62af92426558f7";
      volumes = [
        "/var/lib/private/open-webui:/var/lib/open-webui"
      ];
    };
  };
}
