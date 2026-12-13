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
    # Virtual noise-cancelling mic (RNNoise) alongside the raw hardware input.
    extraConfig.pipewire."99-input-denoising" = {
      "context.modules" = [
        {
          name = "libpipewire-module-filter-chain";
          args = {
            "node.description" = "Noise Cancelling Source";
            "media.name" = "Noise Cancelling Source";
            "filter.graph" = {
              nodes = [
                {
                  type = "ladspa";
                  name = "rnnoise";
                  plugin = "${pkgs.rnnoise-plugin}/lib/ladspa/librnnoise_ladspa.so";
                  label = "noise_suppressor_mono";
                  control = {
                    "VAD Threshold (%)" = 50.0;
                    "VAD Grace Period (ms)" = 200;
                    "Retroactive VAD Grace (ms)" = 0;
                  };
                }
              ];
            };
            "capture.props" = {
              "node.name" = "capture.rnnoise_source";
              "node.passive" = true;
              "audio.rate" = 48000;
            };
            "playback.props" = {
              "node.name" = "rnnoise_source";
              "media.class" = "Audio/Source";
              "audio.rate" = 48000;
            };
          };
        }
      ];
    };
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
