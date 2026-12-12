#!/usr/bin/env bash
# Restarts waybar.service if any active, powered-on sway output has no
# exclusive bar mapped after a short settle window (gtk-layer-shell's 1 s
# initial .configure timeout can leave a surface unmapped on resume/hotplug).
set -u

check() {
  local outputs workspaces
  outputs=$(swaymsg -t get_outputs) || return 1
  workspaces=$(swaymsg -t get_workspaces) || return 1
  printf '%s\n%s\n' "$outputs" "$workspaces" | "$BAR_HEALTH"
}

systemctl --user is-active --quiet waybar.service || exit 0
systemctl --user is-active --quiet screen-lock.service && exit 0
missing=$(check) || exit 0
[ -z "$missing" ] && exit 0

# Wait past gtk-layer-shell's 1 s .configure timeout so a bar still mapping
# on a newly arrived output is not restarted needlessly.
for _ in 1 2 3 4; do
  sleep 0.5
  systemctl --user is-active --quiet waybar.service || exit 0
  systemctl --user is-active --quiet screen-lock.service && exit 0
  missing=$(check) || exit 0
  [ -z "$missing" ] && exit 0
done

echo "waybar-heal: missing bar on $(printf '%s' "$missing" | tr '\n' ' '), restarting waybar.service"
systemctl --user restart waybar.service
