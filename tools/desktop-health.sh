#!/usr/bin/env bash
# Live desktop health check. Run via `make health` after a switch or flake
# update to catch broken waybar modules, unmapped bars, failed units, schema
# warnings, heap-corruption aborts, and recent desktop coredumps.

set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
. "$root/tests/lib.sh"

echo "# systemd units"
sys_failed=$(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | paste -sd' ' -)
check_eq "no failed system units" "" "$sys_failed"
user_failed=$(systemctl --user --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | paste -sd' ' -)
check_eq "no failed user units" "" "$user_failed"

echo "# waybar surface"
missing_bars=$({ swaymsg -t get_outputs; swaymsg -t get_workspaces; } | sh "$root/features/waybar/bar-health.sh")
check_eq "every active output has a mapped bar" "" "$missing_bars"

echo "# waybar polling modules"
waybar_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/waybar/config"
if [ -r "$waybar_cfg" ]; then
  while IFS=$'\t' read -r name cmd rtype; do
    err_file=$(mktemp)
    out=$(sh -c "$cmd" 2>"$err_file")
    rc=$?
    err=$(cat "$err_file")
    rm -f "$err_file"
    if [ "$rc" -ne 0 ]; then
      check_eq "waybar $name exits 0" "0" "$rc (stderr: $err)"
    elif [ -n "$err" ]; then
      check_eq "waybar $name has empty stderr" "" "$err"
    elif [ "$rtype" = "json" ] && [ -n "$out" ] && ! printf '%s' "$out" | jq -e 'type == "object"' >/dev/null 2>&1; then
      check_eq "waybar $name emits valid JSON" "valid JSON" "$out"
    else
      check_eq "waybar $name healthy" "ok" "ok"
    fi
  done < <(
    jq -r '
      (if type == "array" then .[0] else . end)
      | to_entries[]
      | select((.key | startswith("custom/")) and (.value | type == "object")
               and (.value | has("exec")) and (.value | has("interval")))
      | [.key, .value.exec, (.value["return-type"] // "")] | @tsv
    ' "$waybar_cfg"
  )
else
  check_eq "waybar config readable" "readable" "missing: $waybar_cfg"
fi

echo "# current service invocations"
inv_journal() {
  local unit="$1" inv
  inv=$(systemctl --user show -p InvocationID --value "$unit" 2>/dev/null || true)
  [ -n "$inv" ] || return 0
  journalctl --user "_SYSTEMD_INVOCATION_ID=$inv" --no-pager -o cat 2>/dev/null || true
}

wd_schema=$(inv_journal way-displays.service | grep -E 'changed the cfg\.yaml schema|Please upgrade your cfg\.yaml' || true)
check_eq "way-displays has no schema deprecation warnings" "" "$wd_schema"

wb_heap=$(inv_journal waybar.service | grep -E 'free\(\):|malloc\(\):|double free|corrupted' || true)
check_eq "waybar has no child heap-corruption aborts" "" "$wb_heap"

echo "# recent desktop coredumps (24h)"
dumps=$(
  coredumpctl list --since -24h --no-pager --no-legend 2>/dev/null \
    | grep -E '/(waybar|upower|way-displays|swayidle|hyprlock|sway)\b' \
    || true
)
check_eq "no core desktop coredumps in last 24h" "" "$dumps"

finish
