# Our Steel Helix fork (plugin system, upstream PR #8675, plus the native
# coloured-output API used by helix-test-debug), for native x86_64 hosts.
# gs-pi4 keeps the cross build of upstream master (cross.nix).
{ inputs }:
let
  perlGrammarOverlay = _final: previous: {
    perl = previous.perl.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./tree-sitter-perl-glibc-2.44.patch ];
    });
  };
in
final: _prev:
let
  # Upstream helix's flake package wraps `helix-unwrapped` (buildRustPackage)
  # in a runCommand that links runtime/ next to libexec/helix/hx. Overriding
  # the outer derivation drops buildFeatures on the floor, so rebuild the
  # unwrapped binary with the steel feature and re-wrap it with the same
  # runtimeDir.
  base = inputs.helix-steel.packages.${final.stdenv.hostPlatform.system}.default.override {
    grammarOverlays = [ perlGrammarOverlay ];
  };
  unwrapped = base.unwrapped.overrideAttrs (old: {
    # buildRustPackage converts `buildFeatures` into `cargoBuildFlags` before
    # mkDerivation, so overrideAttrs must append to cargoBuildFlags directly.
    cargoBuildFlags = (old.cargoBuildFlags or [ ]) ++ [ "--features=steel" ];
    patches = (old.patches or [ ]) ++ [ ./steel-drop-sync-changes.patch ];
  });
in
{
  helix =
    final.runCommand "helix-${unwrapped.version}"
      {
        inherit (unwrapped) version meta;
        passthru = {
          inherit unwrapped;
          inherit (base) runtimeDir grammars;
        };
      }
      ''
        cp -r ${unwrapped} $out
        chmod -R u+w $out
        mkdir -p $out/libexec/helix
        ln -s ${base.runtimeDir} $out/libexec/helix/runtime
        for f in $out/bin/*; do
          mv "$f" $out/libexec/helix/
          ln -s "../libexec/helix/$(basename "$f")" "$f"
        done
      '';
}
