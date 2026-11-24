{ lib, ... }:

let
  statusStyle = import ../waybar/status-style.nix;
  c = statusStyle.palette;
  fonts = lib.concatMapStringsSep ", " (family: "\"${family}\"") statusStyle.fontFamilies;
in
{
  services.swaync = {
    enable = true;
    settings = {
      positionX = "right";
      positionY = "top";
      # Render above fullscreen apps (default "top" layer sits under them).
      layer = "overlay";
      control-center-layer = "overlay";
      control-center-margin-top = 4;
      control-center-margin-right = 4;
      control-center-width = 420;
      notification-window-width = 420;
      notification-2fa-action = false;
      # Seconds; 0 never expires.
      timeout-low = 5;
      timeout = 20;
      timeout-critical = 0;
      widgets = [
        "title"
        "dnd"
        "notifications"
      ];
    };
    # The waybar palette over the stock stylesheet.
    style = ''
      :root {
        --border-radius: ${toString statusStyle.radius}px;
        --border: 1px solid alpha(${c.pill}, 0.8);
        --noti-bg-hover: alpha(${c.pill}, 0.45);
        --noti-bg-focus: alpha(${c.pill}, 0.45);
        --noti-close-bg: alpha(${c.pill}, 0.6);
        --noti-close-bg-hover: ${c.pill};
        --text-color: ${c.fg};
        --text-color-disabled: ${c.muted};
        --bg-selected: ${c.accent};
        --notification-icon-size: 32px;
        --notification-shadow: none;
        --font-size-body: 12px;
        --font-size-summary: 13px;
      }

      * { font-family: ${fonts}; }

      .notification-row .notification-background .notification,
      .control-center {
        background: alpha(${c.bg}, ${c.bgAlpha});
      }
      .notification-row .notification-background .notification.critical {
        border-color: ${c.urgent};
      }
      .notification-row .notification-background .notification .notification-default-action .notification-content .text-box .summary {
        color: ${c.accent};
      }

      .notification-action > button,
      .widget-title > button,
      .close-button {
        background: alpha(${c.pill}, ${c.pillAlpha});
        color: ${c.fg};
        border: none;
        box-shadow: none;
      }
      .notification-action > button:hover,
      .widget-title > button:hover {
        background: alpha(${c.pill}, 0.7);
      }

      .widget-dnd switch:checked { background: ${c.accent}; }
    '';
  };
}
