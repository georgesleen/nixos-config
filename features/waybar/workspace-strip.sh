#!/bin/sh
# Waybar workspace strip for one output, reading `swaymsg -t get_workspaces`
# JSON on stdin and printing one Waybar JSON line.
#
# The group of the visible workspace is expanded to its slots in brackets;
# every other group on the output collapses to its number. Group N is
# workspaces N0-N9.
# Workspaces below 10 (the wl-mirror workspace and any from before groups)
# stand alone. An output with no visible workspace prints empty text, which
# hides the module.
#
# OUTPUT is the bar's output. GROUP_NAMES (`<group> <name>`) and WS_LABELS
# (`<num> <label>`) are optional state files; a missing file means no names.
# FG, MUTED, ACCENT and URGENT are the Pango colours.

jq_bin="${JQ:-jq}"
groups=""
labels=""
[ -n "${GROUP_NAMES-}" ] && groups=$(cat "$GROUP_NAMES" 2>/dev/null)
[ -n "${WS_LABELS-}" ] && labels=$(cat "$WS_LABELS" 2>/dev/null)

"$jq_bin" -c --arg out "${OUTPUT-}" --arg groups "$groups" --arg labels "$labels" \
  --arg fg "${FG-}" --arg muted "${MUTED-}" --arg accent "${ACCENT-}" --arg urgent "${URGENT-}" '
  def esc: gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;");
  def table: split("\n") | map(capture("^\\s*(?<k>[0-9]+)\\s+(?<v>.*\\S)\\s*$")?)
    | map({key: .k, value: (.v | esc)}) | from_entries;
  def span($color; $attrs; $text): "<span color=\"\($color)\"\($attrs)>\($text)</span>";
  def group: .num / 10 | floor;
  def with($name): if $name == null then "" else " \($name)" end;
  ($groups | table) as $gn
  | ($labels | table) as $wl
  | def gname($g): "\($g)\(with($gn["\($g)"]))";
    def wname: if .num >= 10 then "\(.num % 10)\(with($wl["\(.num)"]))"
      elif $wl["\(.num)"] != null then "\(.num) \($wl["\(.num)"])"
      else .name | sub("^-?[0-9]+:"; "") | esc end;
    def slot: if .visible then span($fg; if .focused then " underline=\"single\" underline_color=\"\($accent)\"" else "" end; wname)
      elif .urgent then span($urgent; ""; wname)
      else span($muted; ""; wname) end;
  [ .[] | select(.output == $out) ] as $here
  | ($here | map(select(.visible)) | first) as $vis
  | if $vis == null then {text: "", tooltip: ""}
    else ($vis | if .num >= 10 then group else null end) as $cur
    | ($here | map(select(.num >= 10)) | group_by(group)) as $grouped
    | {
        text: (
          [ ($here[] | select(.num < 10) | {key: .num, text: slot}),
            ($grouped[] | sort_by(.num) | (.[0] | group) as $g
              | {key: ($g * 10), text: (
                  if $g == $cur then
                    span($accent; " weight=\"bold\""; gname($g)) + " " + span($muted; ""; "[")
                      + (map(slot) | join("  ")) + span($muted; ""; "]")
                  else span(if any(.urgent) then $urgent else $muted end; ""; gname($g)) end)}) ]
          | sort_by(.key) | map(.text) | join("   ")),
        tooltip: (
          [ $grouped[] | sort_by(.num)
            | "Group \(.[0] | group | gname(.)): \(map(wname) | join(", "))" ]
          | join("\n"))
      }
    end
'
