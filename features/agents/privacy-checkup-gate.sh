#!/bin/sh
# Decides whether the monthly privacy checkup may run. Prints one of:
#
#   run                30 days have passed, repo exists, full connectivity
#   skip-missing-repo  privacy-agent repo is not present on this host
#   skip-recent        the last successful checkup is under 30 days old
#   skip-offline       NetworkManager does not report full connectivity
#
# Usage: privacy-checkup-gate.sh <connectivity> <repo-exists> [last-success]
# connectivity is the output of `nmcli networking connectivity check`.
# repo-exists is "yes" when ~/Documents/projects/privacy-agent exists.
# last-success is the Unix time of the last successful checkup, or empty.
# PRIVACY_CHECKUP_NOW overrides the current Unix time (default `date +%s`).

connectivity="${1-}"
repo_exists="${2-}"
last="${3-}"
now="${PRIVACY_CHECKUP_NOW:-$(date +%s)}"
month=$((30 * 24 * 60 * 60))

case "$last" in
  '' | *[!0-9]*) last=0 ;;
esac

if [ "$repo_exists" != yes ]; then
  echo skip-missing-repo
elif [ $((now - last)) -lt "$month" ]; then
  echo skip-recent
elif [ "$connectivity" != full ]; then
  echo skip-offline
else
  echo run
fi
