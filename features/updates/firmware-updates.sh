#!/bin/sh
# Turns `fwupdmgr get-updates --json` on stdin into one tab-separated line per
# device with a pending upgrade: name, current version, newest version, and
# `reboot` or `live`. Prints nothing when there is no upgrade or no input.

jq -r '
  (.Devices // [])[]
  | . as $d
  | ([(.Releases // [])[] | select((.Flags // []) | index("is-upgrade"))] | first) as $r
  | select($r != null)
  | [$d.Name, $d.Version, $r.Version,
     (if (($d.Flags // []) | index("needs-reboot")) then "reboot" else "live" end)]
  | @tsv
' 2>/dev/null
