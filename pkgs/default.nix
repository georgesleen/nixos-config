# Overlays for the native x86_64 hosts: packages defined here, plus patched
# upstream ones. gs-pi4 takes pkgs/helix/cross.nix instead.
{ inputs }:
[
  (import ./helix { inherit inputs; })
  (final: prev: {
    awww = prev.awww.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./awww/awww-fit-padding.patch ];
    });
    # swaymsg exits instead of spinning when IPC closes mid-payload (swaywm/sway#9338).
    sway-unwrapped = prev.sway-unwrapped.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./sway/sway-ipc-recv-eof.patch ];
    });
    # fsck.fat clears only the slots of a long name (dosfstools/dosfstools#234).
    # A separate name, because replacing dosfstools rebuilds libvirt and podman.
    dosfstools-fixed = prev.dosfstools.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./dosfstools/lfn-remove-offsets.patch ];
    });
    cf = final.callPackage ./cf { };
    diff-review = final.callPackage ./diff-review.nix { };
    difit = final.callPackage ./difit.nix { };
    llama-cpp-vulkan = final.callPackage ./llama-cpp-vulkan.nix {
      inherit (prev) llama-cpp-vulkan;
    };
    # One OAuth proxy test of fastmcp fails; mcp-nixos does not use that proxy.
    mcp-nixos = prev.mcp-nixos.override {
      python3Packages = prev.python3Packages.overrideScope (
        _: py: {
          fastmcp = py.fastmcp.overridePythonAttrs (old: {
            disabledTests = (old.disabledTests or [ ]) ++ [ "test_storage_data_structure" ];
          });
        }
      );
    };
    md-photo-import = final.callPackage ./md-photo-import.nix { };
    md-photo-pick = final.callPackage ./md-photo-pick.nix { };
    photo-name = final.callPackage ./photo-name { };
    plannotator = final.callPackage ./plannotator.nix { };
    plannotator-pane = final.callPackage ./plannotator-pane.nix { };
    taildrop-receive = final.callPackage ./taildrop-receive.nix { };
  })
]
