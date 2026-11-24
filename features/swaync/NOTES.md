# swaync

SwayNotificationCenter is the notification daemon. Popups show action buttons inline, and the control center (waybar bell, or `Mod+n`) keeps every notification that is not dismissed, so a missed popup stays reachable. It replaced mako, which can show actions only through an external menu (fuzzel) and keeps no browsable history.

## Timeouts (home.nix)

Critical notifications never expire (`timeout-critical = 0`); the spec says a critical notification must stay until dismissed. The battery notifier depends on this: its critical warning announces a hibernate 60 s out. Normal notifications stay 20 s, because the low-battery warning (urgency normal) fires once per discharge. A popup that times out stays in the control center.
