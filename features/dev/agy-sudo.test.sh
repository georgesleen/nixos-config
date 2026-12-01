#!/bin/sh
# Tests for agy-sudo.sh (inject -A under Antigravity's PTY).
set -u
script="${1:?usage: agy-sudo.test.sh <script> <lib>}"
. "${2:?}"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fake_sudo="$tmp/fake-sudo"
cat > "$fake_sudo" <<'EOF'
#!/bin/sh
printf '%s' "$*"
EOF
chmod +x "$fake_sudo"

conf_with="$tmp/sudo-with.conf"
printf '# comment\nPath askpass /nix/store/fake-askpass\n' > "$conf_with"

conf_without="$tmp/sudo-without.conf"
printf '# no askpass configured\n' > "$conf_without"

run_sudo() {
  SUDO_BIN="$fake_sudo" sh "$script" "$@"
}

check_eq "injects -A when ANTIGRAVITY_AGENT is set and sudo.conf has askpass" \
  "-A nixos-rebuild switch" \
  "$(ANTIGRAVITY_AGENT=1 SUDO_ASKPASS= SUDO_CONF="$conf_with" run_sudo nixos-rebuild switch)"

check_eq "injects -A when SUDO_ASKPASS is set even without sudo.conf" \
  "-A nixos-rebuild switch" \
  "$(ANTIGRAVITY_AGENT=1 SUDO_ASKPASS=/bin/askpass SUDO_CONF="$conf_without" run_sudo nixos-rebuild switch)"

check_eq "passes through when ANTIGRAVITY_AGENT is unset" \
  "nixos-rebuild switch" \
  "$(ANTIGRAVITY_AGENT= SUDO_ASKPASS= SUDO_CONF="$conf_with" run_sudo nixos-rebuild switch)"

check_eq "passes through when no askpass is configured" \
  "nixos-rebuild switch" \
  "$(ANTIGRAVITY_AGENT=1 SUDO_ASKPASS= SUDO_CONF="$conf_without" run_sudo nixos-rebuild switch)"

check_eq "does not duplicate -A" \
  "-A nixos-rebuild switch" \
  "$(ANTIGRAVITY_AGENT=1 SUDO_ASKPASS= SUDO_CONF="$conf_with" run_sudo -A nixos-rebuild switch)"

check_eq "respects -n non-interactive" \
  "-n true" \
  "$(ANTIGRAVITY_AGENT=1 SUDO_ASKPASS= SUDO_CONF="$conf_with" run_sudo -n true)"

check_eq "respects combined -kn non-interactive" \
  "-kn true" \
  "$(ANTIGRAVITY_AGENT=1 SUDO_ASKPASS= SUDO_CONF="$conf_with" run_sudo -kn true)"

check_eq "respects -V version check" \
  "-V" \
  "$(ANTIGRAVITY_AGENT=1 SUDO_ASKPASS= SUDO_CONF="$conf_with" run_sudo -V)"

check_eq "ignores -n belonging to the target command" \
  "-A echo -n hi" \
  "$(ANTIGRAVITY_AGENT=1 SUDO_ASKPASS= SUDO_CONF="$conf_with" run_sudo echo -n hi)"

check_eq "ignores -n after sudo option with argument and command" \
  "-A -u root echo -n hi" \
  "$(ANTIGRAVITY_AGENT=1 SUDO_ASKPASS= SUDO_CONF="$conf_with" run_sudo -u root echo -n hi)"

check_eq "ignores -n after -- separator" \
  "-A -- echo -n hi" \
  "$(ANTIGRAVITY_AGENT=1 SUDO_ASKPASS= SUDO_CONF="$conf_with" run_sudo -- echo -n hi)"

check_eq "injects -A before env assignment" \
  "-A NIXOS_INSTALL_BOOTLOADER=1 nixos-rebuild switch" \
  "$(ANTIGRAVITY_AGENT=1 SUDO_ASKPASS= SUDO_CONF="$conf_with" run_sudo NIXOS_INSTALL_BOOTLOADER=1 nixos-rebuild switch)"

finish
