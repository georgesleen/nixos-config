#!/bin/sh
# Fixture tests for restart-needed.sh against fake booted and current systems.
set -u
script="${1:?usage: restart-needed.test.sh <script> <lib>}"
. "${2:?}"

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export SYSTEM_ROOT="$root"
mkdir -p "$root/run" "$root/store"

# system <name> <kernel> <initrd> <modules>
system() {
  mkdir -p "$root/store/$1"
  for f in "$2" "$3" "$4"; do mkdir -p "$root/store/$f"; done
  ln -sfn "$root/store/$2" "$root/store/$1/kernel"
  ln -sfn "$root/store/$3" "$root/store/$1/initrd"
  ln -sfn "$root/store/$4" "$root/store/$1/kernel-modules"
}
use() { ln -sfn "$root/store/$1" "$root/run/booted-system"; ln -sfn "$root/store/$2" "$root/run/current-system"; }
run() { sh "$script"; }

system a k1 i1 m1
system b k1 i1 m1
system c k2 i1 m1
system d k1 i2 m1
system e k1 i1 m2

use a a
check_eq "the booted system needs no restart" "none" "$(run)"
use a b
check_eq "a new system with the same kernel needs no restart" "none" "$(run)"
use a c
check_eq "a new kernel needs a restart" "restart" "$(run)"
use a d
check_eq "a new initrd needs a restart" "restart" "$(run)"
use a e
check_eq "new kernel modules need a restart" "restart" "$(run)"
finish
