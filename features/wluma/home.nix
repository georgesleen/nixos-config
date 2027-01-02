# Screen brightness from the ambient light sensor; it learns from manual brightness changes.
{ ... }:
{
  services.wluma = {
    enable = true;
    settings = {
      als.iio = {
        path = "/sys/bus/iio/devices";
        thresholds = {
          "0" = "night";
          # wluma has no hysteresis: keep this away from the 20 lux of a lamp-lit room.
          "10" = "dark";
          "80" = "dim";
          "250" = "normal";
          "500" = "bright";
          "800" = "outdoors";
        };
      };
      # `none`: light sensor only, no screen capture.
      output.backlight = [
        {
          name = "eDP-1";
          path = "/sys/class/backlight/intel_backlight";
          capturer = "none";
        }
      ];
      keyboard = [
        {
          name = "keyboard";
          path = "/sys/class/leds/chromeos::kbd_backlight";
        }
      ];
    };
  };
}
