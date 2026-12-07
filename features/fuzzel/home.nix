{ lib, ... }:

let
  statusStyle = import ../waybar/status-style.nix;
  c = statusStyle.palette;
  # fuzzel expects RRGGBBAA without a leading '#'.
  hex = color: alpha: "${lib.removePrefix "#" color}${alpha}";
  font = "${builtins.head statusStyle.fontFamilies}:size=${toString statusStyle.fontSize}";
in
{
  programs.fuzzel = {
    enable = true;
    settings = {
      border = {
        radius = statusStyle.radius;
        selection-radius = 4;
        width = 1;
      };
      colors = {
        background = hex c.bg "eb";
        border = hex c.pill "cc";
        input = hex c.fg "ff";
        match = hex c.accent "ff";
        placeholder = hex c.muted "ff";
        prompt = hex c.accent "ff";
        selection = hex c.pill "cc";
        selection-match = "ffffffff";
        selection-text = hex c.batCharge "ff";
        text = hex c.fg "ff";
      };
      main = {
        # Size by output scale like everything else, not by EDID DPI.
        dpi-aware = "no";
        font = font;
        horizontal-pad = 16;
        inner-pad = 8;
        layer = "overlay";
        lines = 10;
        terminal = "kitty";
        use-bold = "yes";
        vertical-pad = 12;
        width = 60;
      };
    };
  };
}
