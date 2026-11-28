#!/usr/bin/env bash
script="$1"
# shellcheck source=/dev/null
source "$2"

text() { bash "$script" "$@"; }

check_eq 'plain command is shown after the header' \
  $'Run as root:\n\nsudo nixos-rebuild switch\n\n[sudo] password' \
  "$(printf 'sudo\0nixos-rebuild\0switch\0' | text '[sudo] password')"

check_eq 'arguments with spaces and quotes are single-quoted' \
  $'Run as root:\n\nsudo bash -c \'echo "it\'\\\\\'\'s"\' \'\'\n\nPassword:' \
  "$(printf 'sudo\0bash\0-c\0echo "it'"'"'s"\0\0' | text)"

check_eq 'backslashes are doubled for zenity' \
  $'Run as root:\n\nsudo printf \'a\\\\nb\'\n\nPassword:' \
  "$(printf 'sudo\0printf\0a\\nb\0' | text)"

check_eq 'long commands wrap at spaces' \
  $'Run as root:\n\nsudo aaaa\nbbbb cc\n\nPassword:' \
  "$(printf 'sudo\0aaaa\0bbbb\0cc\0' | WIDTH=9 text)"

check_eq 'no command line falls back to the prompt' \
  'Enter password' \
  "$(printf '' | text 'Enter password')"

finish
