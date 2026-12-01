#!/bin/sh
# Force sudo -A under Antigravity's PTY so /etc/sudo.conf's GTK askpass runs.
sudo_bin="${SUDO_BIN:-/run/wrappers/bin/sudo}"
sudo_conf="${SUDO_CONF:-/etc/sudo.conf}"

has_askpass() {
  [ -n "${SUDO_ASKPASS:-}" ] && return 0
  [ -r "$sudo_conf" ] || return 1
  while read -r key kind val; do
    if [ "$key" = "Path" ] && [ "$kind" = "askpass" ] && [ -n "$val" ]; then
      return 0
    fi
  done < "$sudo_conf"
  return 1
}

if [ -n "${ANTIGRAVITY_AGENT:-}" ] && has_askpass; then
  add_askpass=1
  skip_next=0
  for arg in "$@"; do
    if [ "$skip_next" -eq 1 ]; then
      skip_next=0
      continue
    fi
    case "$arg" in
      --) break ;;
      -u|-g|-h|-p|-r|-t|-C|-D|-R|-T|-U|--user|--group|--host|--prompt|--role|--type|--close-from|--chdir|--chroot|--command-timeout|--other-user)
        skip_next=1
        ;;
      -A|--askpass|-n|--non-interactive|-V|--version|--help)
        add_askpass=0
        break
        ;;
      -[!-]*[AnV]*)
        add_askpass=0
        break
        ;;
      -*) ;;
      *) break ;;
    esac
  done
  if [ "$add_askpass" -eq 1 ]; then
    exec "$sudo_bin" -A "$@"
  fi
fi

exec "$sudo_bin" "$@"
