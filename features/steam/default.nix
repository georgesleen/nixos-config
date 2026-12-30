{ ... }:

{
  hardware.graphics.enable32Bit = true;

  # Grant CAP_SYS_NICE so the standalone gamescope session can renice itself.
  programs.gamescope.capSysNice = true;

  programs.steam = {
    enable = true;
    gamescopeSession = {
      enable = true;
      # Handle XF86Audio volume keys inside GamepadUI since sway is not running.
      env.STEAM_ENABLE_VOLUME_HANDLER = "1";
    };
  };
}
