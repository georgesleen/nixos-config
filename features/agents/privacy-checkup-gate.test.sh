#!/bin/sh
# Tests for privacy-checkup-gate.sh.
set -u
script="${1:?usage: privacy-checkup-gate.test.sh <script> <lib>}"
. "${2:?}"
export PRIVACY_CHECKUP_NOW=1000000000
day=86400
g() { sh "$script" "$@"; }

check_eq "first run with full connectivity and repo runs" "run" "$(g full yes)"
check_eq "missing repo skips even when online" "skip-missing-repo" "$(g full no)"
check_eq "empty repo flag skips" "skip-missing-repo" "$(g full '')"
check_eq "29 days ago skips" "skip-recent" "$(g full yes $((1000000000 - 29 * day)))"
check_eq "30 days ago runs" "run" "$(g full yes $((1000000000 - 30 * day)))"
check_eq "recent checkup wins over offline" "skip-recent" "$(g none yes $((1000000000 - day)))"
check_eq "limited connectivity skips" "skip-offline" "$(g limited yes)"
check_eq "captive portal skips" "skip-offline" "$(g portal yes)"
check_eq "missing connectivity skips" "skip-offline" "$(g '' yes)"
check_eq "garbled stamp counts as never" "run" "$(g full yes garbage)"
finish
