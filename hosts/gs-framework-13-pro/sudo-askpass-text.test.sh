#!/usr/bin/env bash
script="$1"
# shellcheck source=/dev/null
source "$2"

text() { bash "$script" "$@"; }

check_eq 'plain command is shown after the header' \
  $'Run as root:\n\n<tt>sudo nixos-rebuild switch</tt>\n\n[sudo] password' \
  "$(printf 'sudo\0nixos-rebuild\0switch\0' | text '[sudo] password')"

check_eq 'arguments with spaces stay quoted' \
  $'Run as root:\n\n<tt>sudo bash -c echo\\ hi</tt>\n\nPassword:' \
  "$(printf 'sudo\0bash\0-c\0echo hi\0' | text)"

check_eq 'markup characters are escaped' \
  $'Run as root:\n\n<tt>sudo sh -c a\\ \\&gt;\\ b\\ \\&amp;\\&amp;\\ \\&lt;c</tt>\n\nPassword:' \
  "$(printf 'sudo\0sh\0-c\0a > b && <c\0' | text)"

check_eq 'no command line falls back to the prompt' \
  'Enter &lt;password&gt;' \
  "$(printf '' | text 'Enter <password>')"

finish
