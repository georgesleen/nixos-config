{ pkgs, ... }:
let
  # Taildrops its arguments to a device chosen in fuzzel.
  taildropSend = pkgs.writeShellApplication {
    name = "taildrop-send";
    runtimeInputs = [
      pkgs.fuzzel
      pkgs.gawk
      pkgs.libnotify
      pkgs.tailscale
    ];
    text = ''
      (( $# > 0 )) || { echo "usage: taildrop-send FILE..." >&2; exit 2; }
      choice=$(tailscale file cp --targets \
        | awk -F'\t' '{ print $2 ($3 == "" ? "" : "  (" $3 ")") }' \
        | fuzzel --dmenu --prompt "Taildrop to: ") || exit 0
      dev=''${choice%% *}
      if tailscale file cp -- "$@" "$dev:"; then
        notify-send "Taildrop" "Sent $# file(s) to $dev"
      else
        notify-send --urgency=critical "Taildrop" "Failed to send to $dev"
      fi
    '';
  };
in
{
  home.packages = [ taildropSend ];
  programs.yazi = {
    enable = true;
    # Installed system-wide; features/bashrc defines its own `y` wrapper.
    enableBashIntegration = false;
    # Feed directories visited in yazi into zoxide's frecency database.
    initLua = ''
      require("zoxide"):setup { update_db = true }
    '';
    settings.mgr = {
      sort_by = "mtime";
      sort_reverse = true;
    };
    plugins = {
      inherit (pkgs.yaziPlugins) wl-clipboard;
    };
    keymap.mgr.prepend_keymap = [
      {
        desc = "Jump to a file or directory via fzf";
        on = [ "/" ];
        run = "plugin fzf";
      }
      {
        desc = "Taildrop to a device";
        on = [
          "c"
          "t"
        ];
        run = "shell 'taildrop-send %s' --orphan";
      }
      {
        desc = "Copy to system clipboard";
        on = [
          "c"
          "y"
        ];
        run = "plugin wl-clipboard";
      }
    ];
    package = null;
  };
}
