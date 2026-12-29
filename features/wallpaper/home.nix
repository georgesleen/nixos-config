{ lib, pkgs, ... }:
let
  snowflakeSvg = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake-white.svg";

  # Badge rings (assets/nixos-emblem.svg) with the authoritative snowflake
  # dropped into the centre.
  emblem =
    pkgs.runCommand "nixos-emblem.png"
      {
        nativeBuildInputs = [
          pkgs.librsvg
          pkgs.imagemagick
        ];
      }
      ''
        rsvg-convert -w 200 -h 200 "${../../assets/nixos-emblem.svg}" -o badge.png
        rsvg-convert -w 110 -h 110 "${snowflakeSvg}" -o snowflake.png
        magick badge.png snowflake.png -gravity NorthWest -geometry +45+45 -composite "$out"
      '';

  # Render one variant: rasterize SVGs to 4K, then optionally inset the badge
  # at 7% of the image width, 3% from the bottom-right corner.
  mkImage =
    name: src: doWatermark:
    pkgs.runCommand "wallpaper-${name}.png"
      {
        nativeBuildInputs = [
          pkgs.librsvg
          pkgs.imagemagick
        ];
      }
      (
        ''
          case "${src}" in
            *.svg) rsvg-convert -w 3840 -h 2160 "${src}" -o base.png ;;
            *)     cp "${src}" base.png ;;
          esac
        ''
        + (
          if doWatermark then
            ''
              w=$(magick identify -format '%w' base.png)
              magick "${emblem}" -resize "$(( w * 7 / 100 ))x" emblem-scaled.png
              magick base.png emblem-scaled.png \
                -gravity SouthEast -geometry "+$(( w * 3 / 100 ))+$(( w * 3 / 100 ))" \
                -composite "$out"
            ''
          else
            ''
              mv base.png "$out"
            ''
        )
      );

  # Normalize a wallpaper-list.nix entry into resolved { light; dark; } store paths.
  # An entry with a single `src` reuses one render for both modes.
  mkEntry =
    i: e:
    let
      doWatermark = e.watermark or false;
      lightSrc = e.light or e.src;
      darkSrc = e.dark or e.src;
    in
    if lightSrc == darkSrc then
      let
        both = mkImage "${toString i}" lightSrc doWatermark;
      in
      {
        dark = both;
        light = both;
      }
    else
      {
        dark = mkImage "${toString i}-dark" darkSrc doWatermark;
        light = mkImage "${toString i}-light" lightSrc doWatermark;
      };

  wallpapers = lib.imap0 mkEntry (import ./wallpaper-list.nix);

  lightList = lib.concatMapStringsSep " " (w: "\"${w.light}\"") wallpapers;
  darkList = lib.concatMapStringsSep " " (w: "\"${w.dark}\"") wallpapers;

  # Apply the wallpaper for the current darkman mode. With --next, advance the
  # rotation index and fade; without it, re-render the current index in place
  # (used by the darkman light/dark hooks and display changes).
  wallpaperApply = pkgs.writeShellApplication {
    name = "wallpaper-apply";
    runtimeInputs = [
      pkgs.awww
      pkgs.darkman
      pkgs.imagemagick
    ];
    text = ''
      light=(${lightList})
      dark=(${darkList})
      count=${builtins.toString (builtins.length wallpapers)}
      state="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/wallpaper-index"

      index=-1
      [ -f "$state" ] && index=$(< "$state")
      transition=none
      if [ "''${1:-}" = "--next" ]; then
        index=$(( (index + 1) % count ))
        transition=fade
      else
        [ "$index" -lt 0 ] && index=0
        index=$(( index % count ))
      fi

      mode=$(darkman get 2>/dev/null || echo dark)
      if [ "$mode" = "light" ]; then
        img="''${light[$index]}"
      else
        img="''${dark[$index]}"
      fi

      # awww's fill colour is RRGGBBAA.
      padding=$(magick "$img" -colorspace sRGB -alpha off -depth 8 -format '%[hex:p{0,0}]' info:)
      awww img "$img" --resize fit --fill-color "$padding"ff --transition-type "$transition" --transition-duration 2
      printf '%d' "$index" > "$state"
    '';
  };
in
{
  home.packages = [ pkgs.awww ];
  systemd.user.services.awww-daemon = {
    Install.WantedBy = [ "sway-session.target" ];
    Service = {
      # --no-cache: awww omits --fill-color from its cache, so its startup
      # restore races wallpaper-refresh and paints black letterbox bars.
      ExecStart = "${pkgs.awww}/bin/awww-daemon --no-cache";
      # Repaint after every start or restart (including auto-restart and HM switches).
      ExecStartPost = "${pkgs.systemd}/bin/systemctl --user start --no-block wallpaper-refresh.service";
      Restart = "always";
      RestartSec = 1;
    };
    Unit = {
      After = [ "sway-session.target" ];
      Description = "awww wallpaper daemon";
      PartOf = [ "sway-session.target" ];
    };
  };
  # Re-render the current wallpaper in the active light/dark mode; poked by the
  # darkman hooks on sunrise/sunset.
  systemd.user.services.wallpaper-refresh = {
    Service = {
      Environment = "WAYLAND_DISPLAY=wayland-1";
      ExecStart = "${wallpaperApply}/bin/wallpaper-apply";
      Restart = "on-failure";
      RestartSec = "500ms";
      Type = "oneshot";
    };
    Unit = {
      After = [ "awww-daemon.service" ];
      Description = "Re-render current wallpaper for the active mode";
      Requires = [ "awww-daemon.service" ];
    };
  };
  systemd.user.services.wallpaper-rotate = {
    Service = {
      Environment = "WAYLAND_DISPLAY=wayland-1";
      ExecStart = "${wallpaperApply}/bin/wallpaper-apply --next";
      Restart = "on-failure";
      Type = "oneshot";
    };
    Unit = {
      After = [ "awww-daemon.service" ];
      Description = "Rotate to next wallpaper";
      Requires = [ "awww-daemon.service" ];
    };
  };
  systemd.user.timers.wallpaper-rotate = {
    Install.WantedBy = [ "sway-session.target" ];
    Timer = {
      OnBootSec = "5s";
      OnCalendar = "daily";
      Persistent = true;
    };
    Unit.Description = "Rotate wallpaper at midnight";
  };
}
