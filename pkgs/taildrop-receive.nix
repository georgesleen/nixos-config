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

    # tailscale writes into a private staging directory, so the inbox never
    # holds a partial file and concurrent callers never share one.
    cache="''${XDG_CACHE_HOME:-$HOME/.cache}"
    mkdir -p "$cache"
    staging=$(mktemp -d "$cache/taildrop-receive.XXXXXX")
    trap 'rm -rf -- "$staging"' EXIT

    # Whether the inbox already holds a file with this stem, any extension.
    taken() {
      local f
      for f in "$inbox/$1" "$inbox/$1".*; do
        [ -e "$f" ] && return 0
      done
      return 1
    }

    receive() {
      # Move every file into the inbox under its own name first, so it is
      # usable at once, then let photo-name rename media in place. Files that
      # share a stem (a Live Photo's image and video) keep one shared stem.
      local -A chosen=()
      local moved=() file base stem ext candidate n
      for file in "$staging"/*; do
        [ -e "$file" ] || continue
        base=$(basename -- "$file")
        stem=$base ext=""
        if [[ $base == ?*.* ]]; then
          stem=''${base%.*} ext=.''${base##*.}
        fi
        if [ -z "''${chosen[$stem]+x}" ]; then
          candidate=$stem n=2
          while taken "$candidate"; do
            candidate=''${stem}_$n
            n=$((n + 1))
          done
          chosen[$stem]=$candidate
        fi
        mv -- "$file" "$inbox/''${chosen[$stem]}$ext"
        moved+=("$inbox/''${chosen[$stem]}$ext")
      done
      [ ''${#moved[@]} -gt 0 ] || return 0
      # Only auto-name in the background --loop daemon; one-shot callers
      # (md-photo-pick) prompt for a name themselves and should not block on llama-server.
      if [ "$loop" -eq 1 ]; then
        photo-name "''${moved[@]}" || true
      fi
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
