# Overlays for the native x86_64 hosts: packages defined here, plus patched
# upstream ones. gs-pi4 takes pkgs/helix/cross.nix instead.
{ inputs }:
[
  (import ./helix { inherit inputs; })
  (final: prev: {
    awww = prev.awww.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./awww/awww-fit-padding.patch ];
    });
    # Hysteresis off on the Framework 13 Pro touchpad (libinput!1537); drop once released.
    libinput = prev.libinput.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [
        ./libinput/touchpad-hysteresis-plugin-disable.patch
        ./libinput/quirks-touchpad-hysteresis.patch
        ./libinput/quirks-framework-13-pro-hysteresis.patch
      ];
    });
    # Temporary bump for qwen4:35b-a3b (requires >= 0.40.21); drop once nixpkgs catches up.
    ollama-vulkan = prev.ollama-vulkan.overrideAttrs (
      finalAttrs: prevAttrs: {
        version = "0.40.21";
        src = prev.fetchFromGitHub {
          owner = "ollama";
          repo = "ollama";
          tag = "v${finalAttrs.version}";
          hash = "sha256-Xz5NVnrMuJIWb5iMhsDB/66d2V4rzuiRJUI7nxVaznk=";
        };
        vendorHash = "sha256-uve9hwFUf+AJC05tu8R5jii6llDGyEe3ZCxnnvede78=";
        passthru = prevAttrs.passthru // rec {
          llamaCppVersion = "b12973";
          llamaCppSrc = prev.fetchFromGitHub {
            owner = "ggml-org";
            repo = "llama.cpp";
            tag = llamaCppVersion;
            hash = "sha256-sgTY3x8G5wCiMdUd33k+OYpYAS4Z6Z3jnHBx0GTHZrc=";
          };
        };
      }
    );
    # swaymsg exits instead of spinning when IPC closes mid-payload (swaywm/sway#9338).
    sway-unwrapped = prev.sway-unwrapped.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./sway/sway-ipc-recv-eof.patch ];
    });
    diff-review = final.callPackage ./diff-review.nix { };
    difit = final.callPackage ./difit.nix { };
    md-photo-import = final.callPackage ./md-photo-import.nix { };
    md-photo-pick = final.callPackage ./md-photo-pick.nix { };
    photo-name = final.callPackage ./photo-name { };
    plannotator = final.callPackage ./plannotator.nix { };
    plannotator-pane = final.callPackage ./plannotator-pane.nix { };
    taildrop-receive = final.callPackage ./taildrop-receive.nix { };
  })
]
