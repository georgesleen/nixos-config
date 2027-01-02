#!/bin/sh
# Fixture tests for lan-audit.sh.
set -u
script="${1:?usage: lan-audit.test.sh <script> <lib>}"
. "${2:?}"

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

run_audit() {
  state="$1"
  shift
  STATE_FILE="$state" sh "$script"
}

# --- 1. Baseline seeding: clean first run emits nothing, alerts on real faults ---
s1="$tmpdir/s1"
out=$(run_audit "$s1" <<'EOF'
NOW 1000
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 0
GW_DNS 9.9.9.9,149.112.112.112
WAN_IP 23.16.66.154
WAN_PORTS
NEIGH 192.168.1.82 48:5f:99:73:47:61
NEIGH 192.168.1.70 06:e4:19:e0:5c:74
EOF
)
check_eq "clean first run produces no alerts" "" "$out"

# Identical second run produces identical state file (zero flash churn).
cp "$s1" "$s1.before"
out=$(run_audit "$s1" <<'EOF'
NOW 2800
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 0
GW_DNS 9.9.9.9,149.112.112.112
WAN_IP 23.16.66.154
WAN_PORTS
NEIGH 192.168.1.82 48:5f:99:73:47:61
EOF
)
check_eq "clean steady run produces no alerts" "" "$out"
check_exit "steady run leaves state byte-identical" 0 cmp -s "$s1.before" "$s1"

# --- 2. UPnP regression, deduplication, unknown tolerance, and recovery ---
out=$(run_audit "$s1" <<'EOF'
NOW 4600
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 1
GW_DNS 9.9.9.9,149.112.112.112
EOF
)
check_eq "UPnP turning on triggers alert" "UPNP_ENABLED gateway=192.168.1.254" "$out"

out=$(run_audit "$s1" <<'EOF'
NOW 6400
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 1
GW_DNS 9.9.9.9,149.112.112.112
EOF
)
check_eq "UPnP staying on does not re-alert" "" "$out"

out=$(run_audit "$s1" <<'EOF'
NOW 8200
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP unknown
GW_DNS 9.9.9.9,149.112.112.112
EOF
)
check_eq "transient unknown UPnP preserves alert state" "" "$out"

out=$(run_audit "$s1" <<'EOF'
NOW 10000
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 1
GW_DNS 9.9.9.9,149.112.112.112
EOF
)
check_eq "UPnP after unknown does not duplicate alert" "" "$out"

# Turn off then back on: must alert again.
run_audit "$s1" <<'EOF' >/dev/null
NOW 11800
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 0
GW_DNS 9.9.9.9,149.112.112.112
EOF
out=$(run_audit "$s1" <<'EOF'
NOW 13600
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 1
GW_DNS 9.9.9.9,149.112.112.112
EOF
)
check_eq "UPnP turning back on after fix alerts again" "UPNP_ENABLED gateway=192.168.1.254" "$out"
run_audit "$s1" <<'EOF' >/dev/null
NOW 14000
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 0
GW_DNS 9.9.9.9,149.112.112.112
EOF

# --- 3. DNS change and gateway MAC spoofing ---
out=$(run_audit "$s1" <<'EOF'
NOW 15000
GW_IP 192.168.1.254
GW_MAC 00:11:22:33:44:55
GW_UPNP 0
GW_DNS 75.153.171.68,75.153.171.124
EOF
)
check_eq "DNS and gateway MAC changes both alert" \
"GW_MAC_CHANGED gateway=192.168.1.254 was=fc:2b:b2:b0:6a:e0 now=00:11:22:33:44:55
DNS_CHANGED was=9.9.9.9,149.112.112.112 now=75.153.171.68,75.153.171.124" "$out"

out=$(run_audit "$s1" <<'EOF'
NOW 16000
GW_IP 192.168.1.254
GW_MAC 00:11:22:33:44:55
GW_UPNP 0
GW_DNS 75.153.171.68,75.153.171.124
EOF
)
check_eq "repeated same DNS and MAC mismatch stays quiet" "" "$out"

# Return to baseline clears alerts.
run_audit "$s1" <<'EOF' >/dev/null
NOW 17000
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 0
GW_DNS 9.9.9.9,149.112.112.112
EOF

# --- 4. WAN exposed ports and skipped WAN checks ---
out=$(run_audit "$s1" <<'EOF'
NOW 18000
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 0
GW_DNS 9.9.9.9,149.112.112.112
WAN_IP 23.16.66.154
WAN_PORTS 80,443
EOF
)
check_eq "exposed WAN ports alert" \
"WAN_PORT_EXPOSED wan=23.16.66.154 port=443
WAN_PORT_EXPOSED wan=23.16.66.154 port=80" "$(printf '%s\n' "$out" | LC_ALL=C sort)"

# Run without WAN_PORTS line (skipped rate-limited check) must NOT clear alert.
out=$(run_audit "$s1" <<'EOF'
NOW 19000
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 0
GW_DNS 9.9.9.9,149.112.112.112
EOF
)
check_eq "skipped WAN check produces no alerts" "" "$out"

out=$(run_audit "$s1" <<'EOF'
NOW 20000
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 0
GW_DNS 9.9.9.9,149.112.112.112
WAN_IP 23.16.66.154
WAN_PORTS 80,443
EOF
)
check_eq "WAN ports after skipped run do not re-alert" "" "$out"

# Clear WAN ports.
run_audit "$s1" <<'EOF' >/dev/null
NOW 21000
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 0
GW_DNS 9.9.9.9,149.112.112.112
WAN_IP 23.16.66.154
WAN_PORTS
EOF

# --- 5. Risky LAN ports vs benign ports ---
out=$(run_audit "$s1" <<'EOF'
NOW 22000
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 0
GW_DNS 9.9.9.9,149.112.112.112
OPEN_PORT 192.168.1.50 80
OPEN_PORT 192.168.1.50 443
OPEN_PORT 192.168.1.50 23
OPEN_PORT 192.168.1.51 445
EOF
)
check_eq "only risky LAN ports alert" \
"RISKY_LAN_PORT host=192.168.1.50 port=23
RISKY_LAN_PORT host=192.168.1.51 port=445" "$(printf '%s\n' "$out" | LC_ALL=C sort)"

out=$(run_audit "$s1" <<'EOF'
NOW 23000
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 0
GW_DNS 9.9.9.9,149.112.112.112
OPEN_PORT 192.168.1.50 23
OPEN_PORT 192.168.1.51 445
EOF
)
check_eq "open risky LAN ports do not re-alert" "" "$out"

# Close ports so later tests stay clean.
run_audit "$s1" <<'EOF' >/dev/null
NOW 24000
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 0
GW_DNS 9.9.9.9,149.112.112.112
EOF

# --- 6. Persistent new hardware MAC vs randomized MAC and returning guest ---
# Randomized MAC (second hex digit 2/6/a/e) never alerts even after >24h.
t=100000
out=""
while [ "$t" -le 190000 ]; do
  step=$(run_audit "$s1" <<EOF
NOW $t
NEIGH 192.168.1.90 22:33:44:55:66:77
EOF
  )
  [ -n "$step" ] && out="$step"
  t=$((t + 3600))
done
check_eq "randomized MAC does not alert even after 24h" "" "$out"

# Hardware MAC seen at t=200000, absent >gap (7200s), seen again at t=300000:
# timer resets so no alert.
run_audit "$s1" <<'EOF' >/dev/null
NOW 200000
NEIGH 192.168.1.91 04:aa:bb:cc:dd:ee
EOF
out=$(run_audit "$s1" <<'EOF'
NOW 300000
NEIGH 192.168.1.91 04:aa:bb:cc:dd:ee
EOF
)
check_eq "returning visitor after gap does not trigger 24h alert" "" "$out"

# Continuous hardware MAC across 24h (in 1h steps) triggers once and promotes.
t=400000
out=""
while [ "$t" -le 486400 ]; do
  step=$(run_audit "$s1" <<EOF
NOW $t
NEIGH 192.168.1.92 08:11:22:33:44:55
EOF
  )
  [ -n "$step" ] && out="$step"
  t=$((t + 3600))
done
check_eq "hardware MAC present 24h alerts once" \
  "PERSISTENT_NEW_DEVICE mac=08:11:22:33:44:55 ip=192.168.1.92 hours=24" "$out"

out=$(run_audit "$s1" <<'EOF'
NOW 490000
NEIGH 192.168.1.92 08:11:22:33:44:55
EOF
)
check_eq "promoted hardware MAC does not alert again" "" "$out"

# --- 7. Explicit EXPECTED_DNS / EXPECTED_GW_MAC on first run ---
s2="$tmpdir/s2"
out=$(STATE_FILE="$s2" EXPECTED_DNS="9.9.9.9,149.112.112.112" sh "$script" <<'EOF'
NOW 1000
GW_IP 192.168.1.254
GW_MAC fc:2b:b2:b0:6a:e0
GW_UPNP 1
GW_DNS 75.153.171.68,75.153.171.124
EOF
)
check_eq "first run alerts on active UPnP and EXPECTED_DNS mismatch" \
"UPNP_ENABLED gateway=192.168.1.254
DNS_CHANGED was=9.9.9.9,149.112.112.112 now=75.153.171.68,75.153.171.124" "$out"

# --- 8. New-device fingerprint attached to persistent device alert ---
t=600000
out=""
while [ "$t" -le 686400 ]; do
  step=$(run_audit "$s1" <<EOF
NOW $t
NEIGH 192.168.1.93 0c:aa:bb:cc:dd:ee
DEV_INFO 0c:aa:bb:cc:dd:ee ports=80,443,9100 title="Brother MFC-L2710DW"
EOF
  )
  [ -n "$step" ] && out="$step"
  t=$((t + 3600))
done
check_eq "new device alert includes fingerprint info" \
  'PERSISTENT_NEW_DEVICE mac=0c:aa:bb:cc:dd:ee ip=192.168.1.93 hours=24 info=ports=80,443,9100 title="Brother MFC-L2710DW"' \
  "$out"

# --- 9. Weekly CISA KEV watch: silent seed, skipped-run preservation, new KEV alert ---
out=$(run_audit "$s1" <<'EOF'
NOW 700000
KEV_CHECKED 1
KEV CVE-2021-20090 Arcadyan Buffalo Firmware
KEV CVE-2025-9377 TP-Link Multiple Routers
EOF
)
check_eq "first KEV run seeds silently without spamming old CVEs" "" "$out"

cp "$s1" "$s1.kev"
out=$(run_audit "$s1" <<'EOF'
NOW 701800
EOF
)
check_eq "skipped weekly KEV run produces no alerts" "" "$out"
check_exit "skipped weekly KEV run preserves state byte-identically" 0 cmp -s "$s1.kev" "$s1"

out=$(run_audit "$s1" <<'EOF'
NOW 1400000
KEV_CHECKED 1
KEV CVE-2021-20090 Arcadyan Buffalo Firmware
KEV CVE-2025-9377 TP-Link Multiple Routers
KEV CVE-2027-99999 Brother MFC-L2710DW | Default admin password derived from serial number.
EOF
)
check_eq "newly published CISA KEV alerts once with summary" \
  'NEW_CISA_KEV cve=CVE-2027-99999 vendor=Brother product=MFC-L2710DW summary="Default admin password derived from serial number."' \
  "$out"

out=$(run_audit "$s1" <<'EOF'
NOW 2100000
KEV_CHECKED 1
KEV CVE-2021-20090 Arcadyan Buffalo Firmware
KEV CVE-2025-9377 TP-Link Multiple Routers
KEV CVE-2027-99999 Brother MFC-L2710DW
EOF
)
check_eq "already-alerted CISA KEV does not repeat" "" "$out"

# --- 10. Error handling: missing NOW exits 2 ---
check_exit "missing NOW exits 2" 2 sh -c "printf 'GW_UPNP 0\n' | STATE_FILE='$tmpdir/s3' sh '$script'"

finish
