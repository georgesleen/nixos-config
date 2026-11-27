# Waybar modules-right entries the lock screen renders, in bar order.
#
# A custom module qualifies only when it polls (has `interval`): one without
# it streams and never exits. Built-ins qualify only when lock-stats.nix
# adapts them.
bar:
let
  adapted = [
    "network"
    "power-profiles-daemon"
    "clock"
  ];
  polled = name: bar ? ${name}.interval;
in
builtins.filter (name: builtins.elem name adapted || polled name) bar.modules-right
