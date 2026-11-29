# Audio via Pipewire

{ pkgs, ... }:

{
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # The built-in card plays through a screen's HDMI/DP audio whenever one is
    # plugged in, and through the speakers otherwise.
    wireplumber.extraConfig."51-hdmi-first" = {
      "device.profile.priority.rules" = [
        {
          matches = [ { "device.name" = "~alsa_card.pci-.*"; } ];
          actions.update-props.priorities = [
            "output:hdmi-stereo+input:analog-stereo"
            "output:hdmi-stereo-extra1+input:analog-stereo"
            "output:hdmi-stereo-extra2+input:analog-stereo"
            "output:hdmi-stereo-extra3+input:analog-stereo"
            "output:analog-stereo+input:analog-stereo"
          ];
        }
      ];
      # A hand-picked profile would otherwise outrank the rule above forever.
      "wireplumber.settings"."device.restore-profile" = false;
    };
  };

  environment.systemPackages = with pkgs; [
    pulsemixer
    bluetuith
  ];
}
