# Weekly system updates: a prebuild of this host with updated flake inputs (on
# branch auto-update in a worktree at ~/.cache/nixos-prebuild), a firmware
# check, and actionable notifications to apply either.
{
  config,
  osConfig,
  pkgs,
  ...
}:
let
  host = osConfig.networking.hostName;
  repo = "/etc/nixos";
  worktree = "${config.xdg.cacheHome}/nixos-prebuild";
  prebuilt = "${worktree}/.gcroots/${host}";
  stamp = "${config.xdg.stateHome}/system-updates/prebuild-last-success";
  kitty = "${config.programs.kitty.package}/bin/kitty";

  path = "${
    pkgs.lib.makeBinPath (
      with pkgs;
      [
        bash
        coreutils
        git
        gnumake
        jq
        less
        libnotify
        networkmanager
        osConfig.nix.package
        systemd
      ]
    )
  }:/run/wrappers/bin:/run/current-system/sw/bin";

  script =
    name: text:
    pkgs.writeShellScript name ''
      export PATH=${path}
      ${text}
    '';

  gate = script "prebuild-gate" (builtins.readFile ./prebuild-gate.sh);
  firmwareUpdates = script "firmware-updates" (builtins.readFile ./firmware-updates.sh);
  restartNeeded = script "restart-needed" (builtins.readFile ./restart-needed.sh);

  # Runs a command in a terminal window that stays open until Enter.
  inTerminal = script "in-terminal" ''
    title=$1
    shift
    exec ${kitty} --title "$title" bash -c '"$@"; status=$?; echo; read -r -p "Finished (exit $status). Press Enter to close." _' bash "$@"
  '';
  # Starts a terminal as its own transient unit, so it outlives the prompt.
  openTerminal = script "open-terminal" ''
    exec systemd-run --user --quiet --collect -- ${inTerminal} "$@"
  '';

  prebuild = script "system-prebuild" ''
    set -euo pipefail
    metered=$(busctl get-property org.freedesktop.NetworkManager \
      /org/freedesktop/NetworkManager org.freedesktop.NetworkManager Metered | cut -d' ' -f2)
    decision=$(${gate} "$metered" "$(nmcli networking connectivity check)" "$(cat ${stamp} 2>/dev/null || true)")
    if [ "$decision" != run ]; then
      echo "$decision"
      exit 0
    fi

    trap 'systemctl --user start --no-block update-prompt@prebuild-failed.service' ERR
    if [ ! -e ${worktree}/.git ]; then
      git -C ${repo} worktree add --force -B auto-update ${worktree} main
    fi
    git -C ${worktree} checkout --force -B auto-update main
    nix flake update --flake ${worktree}
    mkdir -p "$(dirname ${stamp})"
    if git -C ${worktree} diff --quiet flake.lock; then
      echo "flake inputs unchanged"
      date +%s > ${stamp}
      exit 0
    fi
    git -C ${worktree} commit --no-verify --quiet -m "flake: update inputs" flake.lock
    make -C ${worktree} build-${host} test
    date +%s > ${stamp}
    systemctl --user start --no-block update-prompt@prebuild-ready.service
  '';

  apply = script "system-update-apply" ''
    set -euo pipefail
    cd ${repo}
    branch=$(git branch --show-current)
    if [ "$branch" != main ]; then
      echo "${repo} is on branch $branch, not main. Merge auto-update by hand."
      exit 1
    fi
    if ! git merge --no-edit auto-update; then
      git merge --abort 2>/dev/null || true
      echo "The merge of auto-update failed. Nothing changed."
      exit 1
    fi
    pkexec /run/current-system/sw/bin/nixos-rebuild switch --flake ${repo}#${host}
    if [ "$(${restartNeeded})" = restart ]; then
      systemctl --user start --no-block update-prompt@restart.service
    fi
  '';

  prompt = script "update-prompt" ''
    kind=$1

    remindLater() {
      systemctl --user stop "update-remind-$kind.timer" 2>/dev/null || true
      systemd-run --user --quiet --collect --on-active=4h --unit="update-remind-$kind" \
        systemctl --user start "update-prompt@$kind.service"
    }

    # ask <summary> <body> <name=label>...: prints the chosen action name.
    ask() {
      summary=$1
      body=$2
      shift 2
      actions=()
      for a in "$@"; do actions+=(--action="$a"); done
      notify-send --app-name="System updates" --expire-time=0 "''${actions[@]}" "$summary" "$body" || true
    }

    later="later=Remind me in 4 hours"
    case $kind in
      prebuild-ready)
        while :; do
          case $(ask "System update ready" "This week's update is built and tested." \
            "switch=Switch now" "changes=What changed" "$later") in
            switch) exec ${openTerminal} "System update" ${apply} ;;
            changes)
              ${openTerminal} "Update changes" bash -c \
                "nix store diff-closures /run/current-system $(readlink -f ${prebuilt}) | less -R"
              ;;
            later) remindLater; exit 0 ;;
            *) exit 0 ;;
          esac
        done
        ;;
      prebuild-failed)
        while :; do
          case $(ask "System update failed" "The weekly prebuild did not build or pass its tests." \
            "log=Show log" "retry=Retry now") in
            log)
              ${openTerminal} "Prebuild log" bash -c \
                "journalctl --user -u system-prebuild.service -n 300 --no-pager | less -R +G"
              ;;
            retry) exec systemctl --user start --no-block system-prebuild.service ;;
            *) exit 0 ;;
          esac
        done
        ;;
      firmware)
        updates=$(fwupdmgr get-updates --json 2>/dev/null | ${firmwareUpdates})
        [ -n "$updates" ] || exit 0
        body=$(printf '%s\n' "$updates" | while IFS="$(printf '\t')" read -r name old new when; do
          note=""
          [ "$when" = reboot ] && note=" (applies at restart)"
          printf '%s: %s → %s%s\n' "$name" "$old" "$new" "$note"
        done)
        while :; do
          case $(ask "Firmware updates available" "$body" \
            "update=Update now" "details=Details" "$later") in
            update) exec ${openTerminal} "Firmware update" pkexec /run/current-system/sw/bin/fwupdmgr update ;;
            details) ${openTerminal} "Firmware details" bash -c "fwupdmgr get-updates | less -R" ;;
            later) remindLater; exit 0 ;;
            *) exit 0 ;;
          esac
        done
        ;;
      restart)
        case $(ask "Restart required" "The new kernel takes effect after a restart." \
          "restart=Restart now" "$later") in
          restart) exec systemctl reboot ;;
          later) remindLater ;;
        esac
        ;;
    esac
  '';
in
{
  systemd.user.services.system-prebuild = {
    Service = {
      ExecStart = "${prebuild}";
      Nice = 19;
      IOSchedulingClass = "idle";
      Type = "oneshot";
    };
    Unit.Description = "Prebuild ${host} with updated flake inputs";
  };
  # Daily attempts; the gate lets one through per week, on mains power and an unmetered link.
  systemd.user.timers.system-prebuild = {
    Install.WantedBy = [ "timers.target" ];
    Timer = {
      OnCalendar = "03:00";
      Persistent = true;
    };
  };

  systemd.user.services."update-prompt@" = {
    Service.ExecStart = "${prompt} %i";
    Unit.Description = "System update prompt (%i)";
  };
  systemd.user.timers.firmware-check = {
    Install.WantedBy = [ "timers.target" ];
    Timer = {
      OnCalendar = "Mon 10:00";
      Persistent = true;
      Unit = "update-prompt@firmware.service";
    };
  };
}
