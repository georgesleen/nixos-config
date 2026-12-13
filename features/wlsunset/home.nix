# Warm screen colour temperature after sunset (Night Light).
{ ... }:
{
  services.wlsunset = {
    enable = true;
    latitude = "49.2609";
    longitude = "-123.1139";
    systemdTarget = "sway-session.target";
    temperature = {
      day = 6500;
      night = 4000;
    };
  };
}
