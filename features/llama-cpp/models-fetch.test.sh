#!/bin/sh
# Tests for models-fetch.sh.
set -u
script="${1:?usage: models-fetch.test.sh <script> <lib>}"
. "${2:?}"
dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT
mkdir -p "$dir/org/repo/sub"
: >"$dir/org/repo/have.gguf"
: >"$dir/org/repo/sub/part2.gguf"
plan() { printf '%b' "$1" | MODELS_DIR="$dir" sh "$script"; }

check_eq "an empty manifest plans nothing" "" "$(plan '')"
check_eq "a present file is skipped" "" "$(plan 'u1\torg/repo/have.gguf\n')"
check_eq "a missing file is planned" "$(printf 'u2\torg/repo/new.gguf')" "$(plan 'u2\torg/repo/new.gguf\n')"
check_eq "a present split part in a subdirectory is skipped" "" "$(plan 'u3\torg/repo/sub/part2.gguf\n')"
check_eq "only the missing entries of a mixed manifest are planned" \
  "$(printf 'u2\torg/repo/new.gguf\nu4\torg/other/x.gguf')" \
  "$(plan 'u1\torg/repo/have.gguf\nu2\torg/repo/new.gguf\nu4\torg/other/x.gguf\n')"
check_eq "a final line without a newline is read" "$(printf 'u6\torg/repo/last.gguf')" "$(plan 'u6\torg/repo/last.gguf')"
check_eq "blank lines are ignored" "" "$(plan '\n\nu1\torg/repo/have.gguf\n')"

# A partial download (.part) must not count as present.
: >"$dir/org/repo/half.gguf.part"
check_eq "a .part file does not count as the model" "$(printf 'u5\torg/repo/half.gguf')" "$(plan 'u5\torg/repo/half.gguf\n')"

check_exit "an absolute path is rejected" 2 sh -c "printf 'u\t/etc/passwd\n' | MODELS_DIR='$dir' sh '$script'"
check_exit "a .. component is rejected" 2 sh -c "printf 'u\torg/../../x\n' | MODELS_DIR='$dir' sh '$script'"
check_eq "an unsafe line is not planned" "" "$(printf 'u\torg/../x\n' | MODELS_DIR="$dir" sh "$script" 2>/dev/null)"
check_exit "a missing MODELS_DIR fails" 1 sh -c "printf '' | env -u MODELS_DIR sh '$script'"
finish
