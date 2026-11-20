#!/bin/sh
# Tests for workspace-strip.sh, driven by fixture get_workspaces JSON.
set -u
script="${1:?usage: workspace-strip.test.sh <script> <lib>}"
. "${2:?}"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

ws() { # <num> <name> <output> <visible> [focused] [urgent]
  printf '{"num":%s,"name":"%s","output":"%s","visible":%s,"focused":%s,"urgent":%s}' \
    "$1" "$2" "$3" "$4" "${5:-false}" "${6:-false}"
}
# out <output> <json> [group-names] [labels]: the strip for that output.
out() {
  printf '%s' "$2" | OUTPUT="$1" GROUP_NAMES="${3-}" WS_LABELS="${4-}" \
    FG=f MUTED=m ACCENT=a URGENT=u sh "$script"
}
field() { printf '%s' "$1" | "${JQ:-jq}" -r ".$2"; }
text() { field "$(out "$@")" text; }
tip() { field "$(out "$@")" tooltip; }

m() { printf '<span color="m">%s</span>' "$1"; }
u() { printf '<span color="u">%s</span>' "$1"; }
f() { printf '<span color="f">%s</span>' "$1"; }
cur() { printf '<span color="f" underline="single" underline_color="a">%s</span>' "$1"; }
hd() { printf '<span color="a" weight="bold">%s</span>' "$1"; }

docked="[$(ws 11 11 eDP-1 false),$(ws 21 21 DP-4 false),$(ws 22 22 DP-4 true true),$(ws 23 23 DP-4 false),$(ws 31 31 DP-4 false),$(ws 12 12 eDP-1 true)]"

check_eq "visible group expands, others collapse, in number order" \
  "$(hd 2) $(m [)$(m 1)  $(cur 2)  $(m 3)$(m ])   $(m 3)" "$(text DP-4 "$docked")"
check_eq "visible slot on an unfocused output has no underline" \
  "$(hd 1) $(m [)$(m 1)  $(f 2)$(m ])" "$(text eDP-1 "$docked")"
check_eq "tooltip lists every group on the output" "Group 2: 1, 2, 3
Group 3: 1" "$(tip DP-4 "$docked")"

printf '2 pcb\n  3   sim rig  \nnot a line\n' > "$tmp/groups"
printf '21 kicad\n5 notes\n23 R&D\n' > "$tmp/labels"
check_eq "group names and slot labels show, escaped and trimmed" \
  "$(hd '2 pcb') $(m [)$(m '1 kicad')  $(cur 2)  $(m '3 R&amp;D')$(m ])   $(m '3 sim rig')" \
  "$(text DP-4 "$docked" "$tmp/groups" "$tmp/labels")"
check_eq "tooltip carries the names" "Group 2 pcb: 1 kicad, 2, 3 R&amp;D
Group 3 sim rig: 1" "$(tip DP-4 "$docked" "$tmp/groups" "$tmp/labels")"
check_eq "missing state files mean no names" \
  "$(hd 2) $(m [)$(m 1)  $(cur 2)  $(m 3)$(m ])   $(m 3)" "$(text DP-4 "$docked" "$tmp/absent" "$tmp/absent")"

urgent="[$(ws 21 21 DP-4 true true),$(ws 22 22 DP-4 false false true),$(ws 31 31 DP-4 false false true)]"
check_eq "urgent slot and urgent collapsed group are marked" \
  "$(hd 2) $(m [)$(cur 1)  $(u 2)$(m ])   $(u 3)" "$(text DP-4 "$urgent")"

# A name sway still carries from an earlier scheme does not leak into a slot.
legacy="[$(ws 21 '21:2·1 kicad' DP-4 true true)]"
check_eq "slots show the slot number, not the sway name" "$(hd 2) $(m [)$(cur 1)$(m ])" "$(text DP-4 "$legacy")"

mirror="[$(ws 0 0:mirror DP-4 true),$(ws 21 21 DP-4 false)]"
check_eq "the mirror workspace stands alone and every group collapses" \
  "$(f mirror)   $(m 2)" "$(text DP-4 "$mirror")"
loose="[$(ws 5 5 eDP-1 true true),$(ws 6 6 eDP-1 false),$(ws 11 11 eDP-1 false)]"
check_eq "pre-group workspaces stand alone, labelled from the state file" \
  "$(cur '5 notes')   $(m 6)   $(m 1)" "$(text eDP-1 "$loose" "" "$tmp/labels")"
check_eq "an output with no workspaces hides the strip" '{"text":"","tooltip":""}' "$(out HDMI-A-1 "$docked")"

finish
