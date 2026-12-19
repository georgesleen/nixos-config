{
  lib,
  pkgs,
  ...
}:

{
  # Nix keys override; keys Nix does not set stay writable by agy (/config).
  home.activation.agySettings =
    let
      nixSettings = pkgs.writeText "agy-settings.json" (
        builtins.toJSON {
          # Keep all prompt input history entries (default 2000 trims on exit).
          # Saved conversations are already retained indefinitely since agy 1.5.15.
          historySize = -1;
        }
      );
    in
    lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      dir="$HOME/.gemini/antigravity-cli"
      f="$dir/settings.json"
      run mkdir -p "$dir"
      cur='{}'
      [ -f "$f" ] && [ ! -L "$f" ] && [ -s "$f" ] && cur=$(cat "$f")
      if [ -z "''${DRY_RUN:-}" ]; then
        printf '%s' "$cur" | ${pkgs.jq}/bin/jq -s '.[0] * .[1]' - ${nixSettings} > "$f.tmp"
        run mv -f "$f.tmp" "$f"
      fi
    '';
}
