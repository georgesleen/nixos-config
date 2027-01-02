#!/bin/sh
# Evaluates a LAN security snapshot against persisted state and prints one line
# per new alert. Reads tagged snapshot lines on stdin and updates STATE_FILE.
#
# Snapshot format (one record per line, blank lines and # comments ignored):
#   NOW <epoch_seconds>
#   GW_IP <ipv4>
#   GW_MAC <mac>
#   GW_UPNP <0|1|unknown>
#   GW_DNS <ip1,ip2,...>
#   WAN_IP <ipv4>
#   WAN_PORTS <p1,p2,...>     (omit when WAN check was skipped this run)
#   NEIGH <ipv4> <mac>
#   DEV_INFO <mac> <detail...>  (optional fingerprint attached to new-device alert)
#   OPEN_PORT <ipv4> <port>
#   KEV_CHECKED 1               (omit when weekly CISA KEV check was skipped)
#   KEV <cve_id> <vendor> <product...> [| <summary...>]
#
# Environment:
#   STATE_FILE          Path to the state file (required; created if absent).
#   NEW_DEVICE_SECS     Continuous hours*3600 before a new hardware MAC alerts
#                       (default: 86400).
#   NEW_DEVICE_GAP_SECS Absence threshold that resets a pending MAC timer
#                       (default: 7200).
#   EXPECTED_DNS        Optional expected GW_DNS value; defaults to baseline.
#   EXPECTED_GW_MAC     Optional expected GW_MAC value; defaults to baseline.

set -eu

: "${STATE_FILE:?STATE_FILE must be set}"
NEW_DEVICE_SECS="${NEW_DEVICE_SECS:-86400}"
NEW_DEVICE_GAP_SECS="${NEW_DEVICE_GAP_SECS:-7200}"
EXPECTED_DNS="${EXPECTED_DNS:-}"
EXPECTED_GW_MAC="${EXPECTED_GW_MAC:-}"

tmp_state="${STATE_FILE}.tmp.$$"
trap 'rm -f "$tmp_state"' EXIT

awk \
  -v state_in="$STATE_FILE" \
  -v state_out="$tmp_state" \
  -v new_secs="$NEW_DEVICE_SECS" \
  -v gap_secs="$NEW_DEVICE_GAP_SECS" \
  -v exp_dns="$EXPECTED_DNS" \
  -v exp_gw_mac="$EXPECTED_GW_MAC" \
'
function is_hw_mac(m, c) {
  if (length(m) != 17) return 0
  if (m == "00:00:00:00:00:00" || m == "ff:ff:ff:ff:ff:ff") return 0
  # Unicast (bit 0 = 0) and globally administered (bit 1 = 0): second hex digit
  # of the first octet must be 0, 4, 8, or c.
  c = substr(m, 2, 1)
  return (c == "0" || c == "4" || c == "8" || c == "c")
}

function is_risky_port(p) {
  return (p == "21" || p == "23" || p == "445" || p == "3389" || p == "5900")
}

BEGIN {
  seeded = 0
  base_gw_mac = ""
  base_dns = ""
  alert_upnp = 0
  alert_gw_mac = ""
  alert_dns = ""
  now = -1
  gw_ip = ""
  gw_mac = ""
  gw_upnp = "unknown"
  gw_dns = ""
  wan_ip = ""
  wan_checked = 0
  kev_seeded = 0
  kev_checked = 0

  exp_gw_mac = tolower(exp_gw_mac)

  # Load existing state file if present.
  while ((getline line < state_in) > 0) {
    n = split(line, f, " ")
    if (n < 2) continue
    k = f[1]
    if (k == "SEEDED") seeded = f[2] + 0
    else if (k == "BASE_GW_MAC") base_gw_mac = tolower(f[2])
    else if (k == "BASE_DNS") base_dns = f[2]
    else if (k == "ALERT_UPNP") alert_upnp = f[2] + 0
    else if (k == "ALERT_GW_MAC") alert_gw_mac = tolower(f[2])
    else if (k == "ALERT_DNS") alert_dns = f[2]
    else if (k == "ALERT_WAN_PORT") alert_wan_port[f[2]] = 1
    else if (k == "ALERT_LAN_PORT" && n >= 3) alert_lan_port[f[2] " " f[3]] = 1
    else if (k == "KNOWN_MAC") known_mac[tolower(f[2])] = 1
    else if (k == "KEV_SEEDED") kev_seeded = f[2] + 0
    else if (k == "KNOWN_KEV") known_kev[f[2]] = 1
    else if (k == "PENDING_MAC" && n >= 5) {
      pm = tolower(f[2])
      pending_first[pm] = f[3] + 0
      pending_last[pm] = f[4] + 0
      pending_ip[pm] = f[5]
    }
  }
  close(state_in)
}

/^[[:space:]]*$/ || /^[[:space:]]*#/ { next }

{
  tag = $1
  if (tag == "NOW" && NF >= 2 && $2 ~ /^[0-9]+$/) {
    now = $2 + 0
  } else if (tag == "GW_IP" && NF >= 2) {
    gw_ip = $2
  } else if (tag == "GW_MAC" && NF >= 2) {
    gw_mac = tolower($2)
  } else if (tag == "GW_UPNP" && NF >= 2) {
    gw_upnp = $2
  } else if (tag == "GW_DNS" && NF >= 2) {
    gw_dns = $2
  } else if (tag == "WAN_IP" && NF >= 2) {
    wan_ip = $2
  } else if (tag == "WAN_PORTS") {
    wan_checked = 1
    if (NF >= 2 && $2 != "") {
      np = split($2, wp, ",")
      for (i = 1; i <= np; i++) {
        if (wp[i] ~ /^[0-9]+$/) cur_wan_port[wp[i]] = 1
      }
    }
  } else if (tag == "NEIGH" && NF >= 3) {
    nm = tolower($3)
    cur_neigh[nm] = $2
  } else if (tag == "DEV_INFO" && NF >= 3) {
    dm = tolower($2)
    info = $3
    for (i = 4; i <= NF; i++) info = info " " $i
    cur_dev_info[dm] = info
  } else if (tag == "OPEN_PORT" && NF >= 3 && $3 ~ /^[0-9]+$/) {
    if (is_risky_port($3)) cur_lan_port[$2 " " $3] = 1
  } else if (tag == "KEV_CHECKED" && NF >= 2 && $2 == "1") {
    kev_checked = 1
  } else if (tag == "KEV" && NF >= 4) {
    cid = $2
    cur_kev_vendor[cid] = $3
    rest = $4
    for (i = 5; i <= NF; i++) rest = rest " " $i
    sep = index(rest, " | ")
    if (sep > 0) {
      cur_kev_product[cid] = substr(rest, 1, sep - 1)
      cur_kev_summary[cid] = substr(rest, sep + 3)
    } else {
      cur_kev_product[cid] = rest
      cur_kev_summary[cid] = ""
    }
  }
}

END {
  if (now < 0) {
    print "lan-audit: missing NOW timestamp" > "/dev/stderr"
    exit 2
  }

  # 1. Seed baseline on first run without alerting on existing LAN devices.
  if (!seeded) {
    seeded = 1
    if (gw_mac != "") base_gw_mac = gw_mac
    if (gw_dns != "") base_dns = gw_dns
    if (is_hw_mac(gw_mac)) known_mac[gw_mac] = 1
    for (m in cur_neigh) {
      if (is_hw_mac(m)) known_mac[m] = 1
    }
  } else {
    if (base_gw_mac == "" && gw_mac != "") base_gw_mac = gw_mac
    if (base_dns == "" && gw_dns != "") base_dns = gw_dns
  }

  # 2. Gateway UPnP check.
  if (gw_upnp == "1") {
    if (!alert_upnp) {
      printf "UPNP_ENABLED gateway=%s\n", (gw_ip != "" ? gw_ip : "unknown")
      alert_upnp = 1
    }
  } else if (gw_upnp == "0") {
    alert_upnp = 0
  }

  # 3. Gateway MAC change (ARP spoof or rogue gateway).
  target_gw_mac = (exp_gw_mac != "" ? exp_gw_mac : base_gw_mac)
  if (gw_mac != "" && target_gw_mac != "") {
    if (gw_mac != target_gw_mac) {
      if (alert_gw_mac != gw_mac) {
        printf "GW_MAC_CHANGED gateway=%s was=%s now=%s\n", (gw_ip != "" ? gw_ip : "unknown"), target_gw_mac, gw_mac
        alert_gw_mac = gw_mac
      }
    } else {
      alert_gw_mac = ""
    }
  }

  # 4. Router DNS change.
  target_dns = (exp_dns != "" ? exp_dns : base_dns)
  if (gw_dns != "" && target_dns != "") {
    if (gw_dns != target_dns) {
      if (alert_dns != gw_dns) {
        printf "DNS_CHANGED was=%s now=%s\n", target_dns, gw_dns
        alert_dns = gw_dns
      }
    } else {
      alert_dns = ""
    }
  }

  # 5. WAN ports exposed (preserve prior state when WAN check was skipped).
  if (wan_checked) {
    for (p in cur_wan_port) {
      if (!(p in alert_wan_port)) {
        printf "WAN_PORT_EXPOSED wan=%s port=%s\n", (wan_ip != "" ? wan_ip : "unknown"), p
      }
    }
    delete alert_wan_port
    for (p in cur_wan_port) alert_wan_port[p] = 1
  }

  # 6. Risky LAN ports open.
  for (hp in cur_lan_port) {
    if (!(hp in alert_lan_port)) {
      split(hp, parts, " ")
      printf "RISKY_LAN_PORT host=%s port=%s\n", parts[1], parts[2]
    }
  }
  delete alert_lan_port
  for (hp in cur_lan_port) alert_lan_port[hp] = 1

  # 7. Persistent new hardware MACs (ignore randomized MACs and brief visitors).
  for (m in cur_neigh) {
    if (!is_hw_mac(m) || (m in known_mac)) continue
    if (m in pending_first) {
      if ((now - pending_last[m]) > gap_secs) {
        pending_first[m] = now
      }
      pending_last[m] = now
      pending_ip[m] = cur_neigh[m]
      if ((now - pending_first[m]) >= new_secs) {
        hrs = int((now - pending_first[m]) / 3600)
        if (m in cur_dev_info) {
          printf "PERSISTENT_NEW_DEVICE mac=%s ip=%s hours=%d info=%s\n", m, pending_ip[m], hrs, cur_dev_info[m]
        } else {
          printf "PERSISTENT_NEW_DEVICE mac=%s ip=%s hours=%d\n", m, pending_ip[m], hrs
        }
        known_mac[m] = 1
        delete pending_first[m]
        delete pending_last[m]
        delete pending_ip[m]
      }
    } else {
      pending_first[m] = now
      pending_last[m] = now
      pending_ip[m] = cur_neigh[m]
    }
  }

  # Prune pending MACs that disappeared longer than gap_secs.
  for (m in pending_last) {
    if ((now - pending_last[m]) > gap_secs) {
      delete pending_first[m]
      delete pending_last[m]
      delete pending_ip[m]
    }
  }

  # 8. Weekly CISA KEV active-exploit watch (seed silently on first KEV run).
  if (kev_checked) {
    if (!kev_seeded) {
      kev_seeded = 1
      for (cid in cur_kev_vendor) known_kev[cid] = 1
    } else {
      for (cid in cur_kev_vendor) {
        if (!(cid in known_kev)) {
          if (cur_kev_summary[cid] != "") {
            printf "NEW_CISA_KEV cve=%s vendor=%s product=%s summary=\"%s\"\n", \
              cid, cur_kev_vendor[cid], cur_kev_product[cid], cur_kev_summary[cid]
          } else {
            printf "NEW_CISA_KEV cve=%s vendor=%s product=%s\n", \
              cid, cur_kev_vendor[cid], cur_kev_product[cid]
          }
          known_kev[cid] = 1
        }
      }
    }
  }

  # Emit state records.
  print "SEEDED " seeded > state_out
  if (kev_seeded) print "KEV_SEEDED 1" > state_out
  for (cid in known_kev) print "KNOWN_KEV " cid > state_out
  if (base_gw_mac != "") print "BASE_GW_MAC " base_gw_mac > state_out
  if (base_dns != "") print "BASE_DNS " base_dns > state_out
  if (alert_upnp) print "ALERT_UPNP 1" > state_out
  if (alert_gw_mac != "") print "ALERT_GW_MAC " alert_gw_mac > state_out
  if (alert_dns != "") print "ALERT_DNS " alert_dns > state_out
  for (p in alert_wan_port) print "ALERT_WAN_PORT " p > state_out
  for (hp in alert_lan_port) print "ALERT_LAN_PORT " hp > state_out
  for (m in known_mac) print "KNOWN_MAC " m > state_out
  for (m in pending_first) {
    printf "PENDING_MAC %s %d %d %s\n", m, pending_first[m], pending_last[m], pending_ip[m] > state_out
  }
  close(state_out)
}
'

# Sort state deterministically so unchanged runs produce identical files and
# avoid unnecessary flash writes on the Pi SD card.
LC_ALL=C sort "$tmp_state" > "${tmp_state}.sorted"
mv "${tmp_state}.sorted" "$STATE_FILE"
rm -f "$tmp_state"
