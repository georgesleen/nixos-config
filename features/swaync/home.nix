{ ... }:

{
  services.swaync = {
    enable = true;
    settings = {
      positionX = "right";
      positionY = "top";
      # Render above fullscreen apps (default "top" layer sits under them).
      layer = "overlay";
      control-center-layer = "overlay";
      # Seconds; 0 never expires.
      timeout-low = 5;
      timeout = 20;
      timeout-critical = 0;
      widgets = [
        "title"
        "dnd"
        "notifications"
      ];
    };
  };
}
