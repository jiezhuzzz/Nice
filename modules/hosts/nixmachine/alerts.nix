# SAFETY: everything goes to one topic on the public ntfy.sh, where knowing the
# topic's name is all it takes to read it.
{
  den.aspects.nixmachine.alerts.nixos =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      host = config.networking.hostName;
      topic = config.age.secrets.ntfy-topic.path;

      push = pkgs.writeShellScript "push-alert" ''
        exec ${lib.getExe pkgs.curl} -fsS -o /dev/null --max-time 20 --retry 5 "$@" "https://ntfy.sh/$(< ${topic})"
      '';
    in
    {
      services.smartd.notifications.mail = {
        enable = true;
        mailer = pkgs.writeShellScript "smartd-push" ''
          exec ${push} -H "Title: $SMARTD_SUBJECT" -H "Priority: high" --data-raw "$SMARTD_FULLMESSAGE"
        '';
      };

      services.zfs.zed.settings = {
        # The zedlets source this file, so the secret is read when an event fires.
        ZED_NTFY_TOPIC = "$(${pkgs.coreutils}/bin/cat ${topic})";
        ZED_NOTIFY_DATA = true;
        # Upstream's default, which NixOS drops by writing the whole file itself.
        ZED_SYSLOG_SUBCLASS_EXCLUDE = "history_event";
      };

      systemd.services.health-check = {
        description = "Report new problems and postpone the dead-man alert";
        startAt = "*:0/15";
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        path = [
          config.boot.zfs.package
          pkgs.gawk
        ];
        serviceConfig = {
          Type = "oneshot";
          StateDirectory = "health-check";
        };
        script = ''
          problems=$(
            zpool status -x | awk '$1 ~ /^(pool|state|errors):$/'
            zpool list -Hpo name,capacity | awk '$2 >= 80 { print "pool " $1 " is " $2 "% full" }'
            # ZFS sends small blocks to the HDDs once special is 75% full.
            zpool list -vHp tank | awk -F '\t' '/^special/ { special = 1 } special && $2 ~ /^mirror/ && $9 >= 70 { print "special vdev is " $9 "% full" }'
            # LVFS answers 503 often enough to be noise.
            systemctl --failed --no-legend --plain | awk '!/^fwupd-refresh/ { print "failed unit " $1 }'
            if (( $(cut -d . -f 1 /proc/uptime) < 1800 )) && journalctl -b -q -t systemd-journald -g 'uncleanly shut down' | grep -q .; then
              echo "previous shutdown was unclean"
            fi
          )

          reported=$STATE_DIRECTORY/reported
          touch "$reported"
          if [[ $problems != "$(< "$reported")" ]]; then
            ${push} -H "Title: ${host} health" --data-raw "''${problems:-All clear}"
            printf %s "$problems" > "$reported"
          fi

          # ntfy replaces a scheduled message that has the same sequence id, so this
          # one is delivered only after three runs in a row are missing. Last, so
          # that a pool that hangs the checks above counts as silence.
          ${push} -H "X-Sequence-ID: ${host}-silent" -H "Delay: 45m" -H "Title: ${host} is silent" -H "Priority: high" --data-raw "No health check for 45 minutes: down, hung or offline."
        '';
      };
    };
}
