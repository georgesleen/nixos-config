#!/usr/bin/env bash
set -euo pipefail
script="${1:?usage: battery-idle.test.sh <script> <lib>}"
. "${2:?}"
script=$(realpath "$script")
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
export BATTERY_IDLE_SYSFS="$fixture/sys"
export BATTERY_IDLE_STATE="$fixture/state"
export BATTERY_IDLE_FIXTURE="$fixture"
export PATH="$fixture/bin:$PATH"
mkdir -p "$fixture/bin" "$BATTERY_IDLE_SYSFS/class/power_supply/BAT1" \
    "$BATTERY_IDLE_SYSFS/class/backlight/intel_backlight" \
    "$BATTERY_IDLE_SYSFS/class/leds/chromeos::kbd_backlight"
backlight="$BATTERY_IDLE_SYSFS/class/backlight/intel_backlight"
kbd="$BATTERY_IDLE_SYSFS/class/leds/chromeos::kbd_backlight"
cat > "$fixture/bin/brightnessctl" <<'STUB'
#!/usr/bin/env bash
dev="${1#--device=}"
if [[ "$dev" == intel_backlight ]]; then
    printf '%s\n' "$3" > "$BATTERY_IDLE_SYSFS/class/backlight/intel_backlight/brightness"
else
    printf '%s\n' "$3" > "$BATTERY_IDLE_SYSFS/class/leds/$dev/brightness"
fi
if [[ $(cat "$BATTERY_IDLE_FIXTURE/wluma") == active ]]; then
    printf '%s:%s\n' "$dev" "$3" >> "$BATTERY_IDLE_FIXTURE/learned"
fi
STUB
cat > "$fixture/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
[[ "$*" == *wluma.service* ]] || exit 0
case "$2" in
    is-active) [[ $(cat "$BATTERY_IDLE_FIXTURE/wluma") == active ]] ;;
    start) echo active > "$BATTERY_IDLE_FIXTURE/wluma" ;;
    stop) echo inactive > "$BATTERY_IDLE_FIXTURE/wluma" ;;
esac
STUB
cat > "$fixture/bin/swaymsg" <<'STUB'
#!/usr/bin/env bash
if [[ "$1" == -t ]]; then
    cat "$BATTERY_IDLE_FIXTURE/outputs"
else
    printf '%s\n' "$*" >> "$BATTERY_IDLE_FIXTURE/actions"
fi
STUB
# Stubs run under this bash: a build sandbox has no /usr/bin/env.
sed -i "1s|^#!/usr/bin/env bash$|#!$BASH|" "$fixture/bin/"*
chmod +x "$fixture/bin/"*
reset_fixture() {
    rm -rf "$BATTERY_IDLE_STATE"
    rm -rf "$BATTERY_IDLE_SYSFS/class/power_supply/ACAD" "$BATTERY_IDLE_SYSFS/class/power_supply/USB"
    printf 'Discharging\n' > "$BATTERY_IDLE_SYSFS/class/power_supply/BAT1/status"
    printf '600\n' > "$backlight/brightness"
    printf '1000\n' > "$backlight/max_brightness"
    printf '25\n' > "$kbd/brightness"
    printf '[{"name":"eDP-1","active":true,"power":true},{"name":"DP-6","active":true,"power":true}]\n' > "$fixture/outputs"
    : > "$fixture/actions"
    : > "$fixture/learned"
    echo active > "$fixture/wluma"
}
run() { bash "$script" "$1"; }
reset_fixture
run dim
check_eq 'dim to ten percent' 100 "$(cat "$backlight/brightness")"
run dim
run restore
check_eq 'repeated dim retains original brightness' 600 "$(cat "$backlight/brightness")"
check_eq 'brightness-only dim does not change outputs' '' "$(cat "$fixture/actions")"
reset_fixture
run dim
check_eq 'wluma is stopped while dimmed' inactive "$(cat "$fixture/wluma")"
run restore
check_eq 'wluma runs again after restore' active "$(cat "$fixture/wluma")"
check_eq 'wluma learns neither dim nor restore' '' "$(cat "$fixture/learned")"
reset_fixture
echo inactive > "$fixture/wluma"
run dim
run restore
check_eq 'a stopped wluma stays stopped' inactive "$(cat "$fixture/wluma")"
reset_fixture
printf '50\n' > "$backlight/brightness"
run dim
run restore
check_eq 'already dimmer brightness never increases' 50 "$(cat "$backlight/brightness")"
reset_fixture
run dim
printf '250\n' > "$backlight/brightness"
run restore
check_eq 'user brightness change wins over restore' 250 "$(cat "$backlight/brightness")"
reset_fixture
run dim
printf 'Charging\n' > "$BATTERY_IDLE_SYSFS/class/power_supply/BAT1/status"
run dim
check_eq 'AC dim action restores instead of dimming' 600 "$(cat "$backlight/brightness")"
run off
check_eq 'AC off action does not power down outputs' '' "$(cat "$fixture/actions")"
reset_fixture
printf '[{"name":"eDP-1","active":false,"power":false},{"name":"DP-6","active":true,"power":true}]\n' > "$fixture/outputs"
run dim
run off
run restore
check_eq 'disabled internal panel is untouched' 600 "$(cat "$backlight/brightness")"
check_eq 'disabled panel is never enabled' '' "$(cat "$fixture/actions")"
reset_fixture
run off
printf '[{"name":"eDP-1","active":true,"power":false}]\n' > "$fixture/outputs"
run off
run restore
check_eq 'off and restore address only internal output once' $'output eDP-1 dpms off\noutput eDP-1 dpms on' "$(cat "$fixture/actions")"
reset_fixture
run off
printf '[{"name":"eDP-1","active":false,"power":false}]\n' > "$fixture/outputs"
run restore
check_eq 'restore skips a subsequently disabled panel' 'output eDP-1 dpms off' "$(cat "$fixture/actions")"
reset_fixture
printf 'Full\n' > "$BATTERY_IDLE_SYSFS/class/power_supply/BAT1/status"
run dim
check_eq 'non-discharging battery is not dimmed' 600 "$(cat "$backlight/brightness")"
reset_fixture
run dim
mkdir -p "$BATTERY_IDLE_SYSFS/class/power_supply/USB"
printf 'USB\n' > "$BATTERY_IDLE_SYSFS/class/power_supply/USB/type"
printf '1\n' > "$BATTERY_IDLE_SYSFS/class/power_supply/USB/online"
run restore-if-ac
check_eq 'online USB accessory does not restore on battery' 100 "$(cat "$backlight/brightness")"
mkdir -p "$BATTERY_IDLE_SYSFS/class/power_supply/ACAD"
printf 'Mains\n' > "$BATTERY_IDLE_SYSFS/class/power_supply/ACAD/type"
printf '1\n' > "$BATTERY_IDLE_SYSFS/class/power_supply/ACAD/online"
run restore-if-ac
check_eq 'mains online restores even while battery supplements charger' 600 "$(cat "$backlight/brightness")"
run dim
run off
check_eq 'mains online prevents dim while battery discharges' 600 "$(cat "$backlight/brightness")"
check_eq 'mains online prevents panel off while battery discharges' '' "$(cat "$fixture/actions")"

reset_fixture
run off
check_eq 'battery panel off zeroes keyboard backlight' 0 "$(cat "$kbd/brightness")"
check_eq 'wluma is stopped while keyboard is off' inactive "$(cat "$fixture/wluma")"
run restore
check_eq 'restore brings keyboard backlight back' 25 "$(cat "$kbd/brightness")"
check_eq 'wluma runs again after keyboard restore' active "$(cat "$fixture/wluma")"
check_eq 'wluma learns neither keyboard off nor restore' '' "$(cat "$fixture/learned")"

reset_fixture
run kbd-off
check_eq 'global kbd-off zeroes keyboard backlight' 0 "$(cat "$kbd/brightness")"
check_eq 'global kbd-off stops wluma' inactive "$(cat "$fixture/wluma")"
run kbd-restore
check_eq 'global kbd-restore brings keyboard backlight back' 25 "$(cat "$kbd/brightness")"
check_eq 'global kbd-restore restarts wluma' active "$(cat "$fixture/wluma")"

reset_fixture
run dim
run off
run kbd-off
mkdir -p "$BATTERY_IDLE_SYSFS/class/power_supply/ACAD"
printf 'Mains\n' > "$BATTERY_IDLE_SYSFS/class/power_supply/ACAD/type"
printf '1\n' > "$BATTERY_IDLE_SYSFS/class/power_supply/ACAD/online"
run restore-if-ac
check_eq 'AC restore keeps keyboard off while global DPMS holds it' 0 "$(cat "$kbd/brightness")"
check_eq 'AC restore keeps wluma paused while global DPMS holds keyboard' inactive "$(cat "$fixture/wluma")"
run kbd-restore
check_eq 'global kbd-restore restores original keyboard level after battery off' 25 "$(cat "$kbd/brightness")"
check_eq 'global kbd-restore restarts wluma once all holds clear' active "$(cat "$fixture/wluma")"

reset_fixture
run kbd-off
printf '40\n' > "$kbd/brightness"
run kbd-restore
check_eq 'manual keyboard change wins over restore' 40 "$(cat "$kbd/brightness")"

reset_fixture
printf '0\n' > "$kbd/brightness"
run kbd-off
check_eq 'zero keyboard still pauses wluma on screen off' inactive "$(cat "$fixture/wluma")"
run kbd-restore
check_eq 'zero keyboard stays zero on restore' 0 "$(cat "$kbd/brightness")"
check_eq 'zero keyboard still restarts wluma on restore' active "$(cat "$fixture/wluma")"

finish
