{ den, ... }: {
  den.aspects.nixmachine = {
    includes = with den.aspects; [
      nixos-server
      audio
      firmware
      nixmachine._
    ];

    nixos =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        # ZFS refuses to import a pool last touched by a different host id, so
        # this must never change.
        networking.hostId = "1d847e7e";

        # /boot/.fallback is a spare ESP: systemd-boot doesn't mirror ESPs.
        # Deliberately NOT pinning linuxPackages_latest: ZFS lags the newest
        # kernel.
        boot.loader.systemd-boot.enable = true;
        boot.loader.systemd-boot.memtest86.enable = true;
        boot.loader.systemd-boot.extraInstallCommands = ''
          if ${pkgs.util-linux}/bin/mountpoint -q /boot/.fallback; then
            ${pkgs.rsync}/bin/rsync -rt --delete --exclude=/.fallback /boot/ /boot/.fallback/
            # Reads all of its input: with pipefail, `grep -q` would look like no match.
            if ! ${pkgs.efibootmgr}/bin/efibootmgr | ${pkgs.gnugrep}/bin/grep -i "$(${pkgs.util-linux}/bin/findmnt -no PARTUUID /boot/.fallback)" >/dev/null; then
              ${pkgs.efibootmgr}/bin/efibootmgr --quiet --create --index 1 --disk ${config.disko.devices.disk.nvme1.device} --part 1 --label "NixOS spare ESP" --loader '\EFI\systemd\systemd-bootx64.efi' ||
                echo "warning: no firmware boot entry for the spare ESP" >&2
            fi
          else
            echo "warning: /boot/.fallback is not mounted, spare ESP not synced" >&2
          fi
        '';

        boot.supportedFilesystems = [ "zfs" ];
        boot.zfs.forceImportRoot = false;
        boot.kernelParams = [
          # ZFS otherwise lets the ARC take all but 1G of RAM, which pushes games
          # into swap.
          "zfs.zfs_arc_max=${toString (12 * 1024 * 1024 * 1024)}"
          # On this CPU detection only logs, and Steam trips it up to 12k times a
          # second.
          "split_lock_detect=off"
          # Otherwise the TV shows an idle console for days.
          "consoleblank=300"
        ];
        # Puts the HDD temperatures in btm.
        boot.kernelModules = [ "drivetemp" ];

        services.zfs.autoScrub.enable = true;
        services.zfs.trim.enable = true;

        services.smartd.enable = true;
        # A long self-test of one drive a day from the 8th, because a scrub reads only
        # allocated blocks. Alert at 60 C, without a log line for every degree.
        services.smartd.defaults.autodetected = "-a -I 190 -I 194 -W 0,45,60 -s L/../08/./02:024";
        systemd.settings.Manager.RuntimeWatchdogSec = "30s";

        zramSwap.enable = true;
        # Every OOM kill in 2026 came with zram full while it used under 3.1G of RAM.
        zramSwap.memoryPercent = 100;

        # The user manager's own user.slice, where rootless podman and SSH zellij run
        # (see zellij.nix). The rest of the RAM is for a game and the services.
        systemd.user.slices.user.sliceConfig = {
          MemoryMax = "18G";
          MemorySwapMax = "8G";
        };

        networking.useDHCP = lib.mkDefault true;
        # dhcpcd otherwise gives podman's veths a link-local address and route.
        networking.dhcpcd.denyInterfaces = [ "veth*" ];

        # Unset leaves no /etc/localtime, which Steam's UI reads as the invalid
        # zone "Etc/Unknown" and crashes.
        time.timeZone = "America/Chicago";

        networking.nftables.enable = true;

        security.rtkit.enable = true;

        hardware.graphics = {
          enable = true;
          enable32Bit = true;
        };

        environment.systemPackages = with pkgs; [
          alsa-utils
          efibootmgr
          ethtool
          pciutils
          smartmontools
          usbutils
        ];
      };

    provides.to-users = {
      includes = with den.aspects; [
        gaming
        rclone
      ];

      # Driven over SSH, which has no seat session to hand out /dev/snd ACLs.
      user.extraGroups = [ "audio" ];
    };
  };
}
