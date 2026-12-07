# Personal packages shared across my interactive machines

{ pkgs, ... }:

let
  ltspice = pkgs.writeShellScriptBin "ltspice" ''
    set -euo pipefail
    prefix="''${XDG_CACHE_HOME:-$HOME/.cache}/ltspice/wineprefix"
    exe="$prefix/drive_c/Program Files/ADI/LTspice/LTspice.exe"
    export WINEPREFIX="$prefix"
    export WINEDEBUG="-all"
    export WINEDLLOVERRIDES="mscoree,mshtml="

    if [ ! -f "$exe" ]; then
      mkdir -p "$(dirname "$prefix")"
      msi="$(mktemp --suffix=.msi)"
      trap 'rm -f "$msi"' EXIT
      echo "Installing LTspice into $prefix ..." >&2
      ${pkgs.curl}/bin/curl -fsSL -o "$msi" "https://ltspice.analog.com/software/LTspice64.msi"
      DISPLAY= WAYLAND_DISPLAY= ${pkgs.wineWow64Packages.stable}/bin/wine msiexec /i "$msi" /qn
    fi

    batch=0
    for arg in "$@"; do
      if [ "$arg" = "-b" ]; then
        batch=1
        break
      fi
    done

    if [ "$batch" -eq 1 ]; then
      exec ${pkgs.xvfb-run}/bin/xvfb-run -a env WAYLAND_DISPLAY= \
        ${pkgs.wineWow64Packages.stable}/bin/wine "$exe" "$@"
    else
      exec ${pkgs.wineWow64Packages.stable}/bin/wine "$exe" "$@"
    fi
  '';
in
{
  environment.systemPackages = with pkgs; [
    libreoffice # office suite
    discord # messaging service
    slack # messaging service (business)
    obsidian # Markdown notes
    qbittorrent # torrenting client
    jellyfin # media server
    python313Packages.grip # render GitHub flavoured Markdown
    vlc # media player
    obs-studio # Capture and streaming; also views the microscope loopback node
    v4l-utils # V4l2 device query and control from the shell
    moonlight-qt # Game stream client for Sunshine on the win11 VM
    kdePackages.okular # PDF viewer
    inkscape # vector graphics editor
    d2 # text-based block diagrams
    openscad # parametric 3D CAD
    # GDK_BACKEND=x11: on native Wayland, eeschema hangs in eglSwapBuffers when a dialog opens.
    (kicad.overrideAttrs (old: {
      makeWrapperArgs = old.makeWrapperArgs ++ [
        "--set"
        "GDK_BACKEND"
        "x11"
      ];
    })) # schematic capture and PCB design
    ngspice # circuit simulator used with KiCad
    wineWow64Packages.stable # run Windows tools (LTspice)
    xvfb-run # headless X display for batch LTspice runs
    ltspice # ADI LTspice via Wine (auto-installs into ~/.cache/ltspice)
    inlyne # GPU-accelerated native Markdown viewer with inline image support
    mdcat # terminal Markdown viewer with Kitty inline image support
    easyeda2kicad # rip symbols from jlc for KiCad
    zed-editor # code editor
    zoom-us # video conferencing
    pandoc # Markdown Renderer
    texliveMedium # LaTeX engine
    delfin # Jellyfin client
    rpi-imager # Raspberry Pi SD card flasher
  ];
}
