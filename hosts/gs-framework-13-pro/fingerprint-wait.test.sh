#!/bin/sh
# Fixture tests for fingerprint-wait.sh, driven by captured dbus-monitor output.
set -u
script="${1:?usage: fingerprint-wait.test.sh <script> <lib>}"
. "${2:?usage: fingerprint-wait.test.sh <script> <lib>}"

hdr='sender=:1.1 -> destination=(null destination) serial=1 path=/net/reactivated/Fprint/Device/0; interface=net.reactivated.Fprint.Device;'
# start <client>
start() { printf 'method call time=1 sender=%s -> destination=:1.1 serial=2 path=/net/reactivated/Fprint/Device/0; interface=net.reactivated.Fprint.Device; member=VerifyStart\n   string "any"\nsignal time=2 %s member=VerifyFingerSelected\n   string "right-thumb"\n' "$1" "$hdr"; }
start="$(start :1.42)"
# status <result> <done>
status() { printf 'signal time=3 %s member=VerifyStatus\n   string "%s"\n   boolean %s\n' "$hdr" "$1" "$2"; }
call() { printf 'method call time=4 %s member=%s\n' "$hdr" "$1"; }

run() { printf '%s\n' "$1" | sh "$script"; }

check_eq "a match ends the wait" "on :1.42
off" "$(run "$start
$(status verify-match true)")"

check_eq "a retry keeps waiting" "on :1.42" "$(run "$start
$(status verify-retry-scan false)")"

check_eq "a retry then a no-match ends the wait" "on :1.42
off" "$(run "$start
$(status verify-retry-scan false)
$(status verify-no-match true)")"

check_eq "VerifyStop ends the wait" "on :1.42
off" "$(run "$start
$(call VerifyStop)")"

check_eq "Release ends the wait" "on :1.42
off" "$(run "$start
$(call Release)")"

check_eq "a boolean outside VerifyStatus is ignored" "on :1.42" "$(run "$start
signal time=5 $hdr member=EnrollStatus
   string \"enroll-completed\"
   boolean true")"

check_eq "nothing before a verify prints nothing" "" "$(run "$(call Claim)
$(status verify-match true)")"

check_eq "a second verify names its own client" "on :1.42
off
on :1.77" "$(run "$start
$(status verify-match true)
$(start :1.77)")"

finish
