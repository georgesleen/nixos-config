#!/bin/sh
# Prints `restart` when the active system's kernel, initrd or kernel modules
# differ from the booted system's, otherwise `none`. Reads the system links
# under $SYSTEM_ROOT (default /).

root="${SYSTEM_ROOT:-/}"

for part in kernel initrd kernel-modules; do
  booted=$(readlink -f "$root/run/booted-system/$part" 2>/dev/null)
  current=$(readlink -f "$root/run/current-system/$part" 2>/dev/null)
  if [ "$booted" != "$current" ]; then
    echo restart
    exit 0
  fi
done
echo none
