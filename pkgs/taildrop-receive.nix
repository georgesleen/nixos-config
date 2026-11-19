# Take files out of tailscaled's Taildrop inbox and name them. See NOTES.md.

{
  coreutils,
  lib,
  photo-name,
  tailscale,
  writeShellApplication,
}:

writeShellApplication {
  meta = {
    description = "Receive Taildrop files into a directory, named by photo-name";
    mainProgram = "taildrop-receive";
    platforms = lib.platforms.linux;
  };
  name = "taildrop-receive";
  runtimeInputs = [
    coreutils
    photo-name
    tailscale
  ];
  text = ''
    usage() {
      echo "usage: taildrop-receive [--loop] DIR" >&2
      exit 2
    }

    loop=0
    case "''${1-}" in
      --loop) loop=1; shift ;;
    esac
    [ $# -eq 1 ] || usage
    inbox="$1"
    mkdir -p "$inbox"

    # Files land in a private staging directory first, so the inbox only ever
    # holds complete, named files and concurrent callers never share one.
    cache="''${XDG_CACHE_HOME:-$HOME/.cache}"
    mkdir -p "$cache"
    staging=$(mktemp -d "$cache/taildrop-receive.XXXXXX")
    trap 'rm -rf -- "$staging"' EXIT

    receive() {
      # photo-name moves media into the inbox, under their own names when the
      # description fails; anything else moves here without clobbering.
      photo-name --into "$inbox" "$staging" || true
      for file in "$staging"/*; do
        [ -e "$file" ] || continue
        base=$(basename -- "$file")
        target="$inbox/$base"
        n=2
        while [ -e "$target" ]; do
          target="$inbox/''${base%.*}_$n.''${base##*.}"
          n=$((n + 1))
        done
        mv -- "$file" "$target"
      done
    }

    if [ "$loop" -eq 0 ]; then
      tailscale file get --conflict=rename "$staging"
      receive
      exit
    fi
    while tailscale file get --wait --conflict=rename "$staging"; do
      receive
    done
    exit 1
  '';
}
