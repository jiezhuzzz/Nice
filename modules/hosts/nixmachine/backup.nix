# The pools share two NVMes (see disko.nix), so losing both takes every local
# copy. Restoring needs restic-password, so keep a copy of it outside
# Vaultwarden, whose data is what this protects.
{ nice, ... }: {
  den.aspects.nixmachine.backup.nixos =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (config.home-manager.users.${nice.user.name}.programs.rclone.remotes) gdrive;
    in
    {
      services.restic.backups.offsite = {
        repository = "rclone:gdrive:backups/${config.networking.hostName}";
        passwordFile = config.age.secrets.restic-password.path;
        # rclone rewrites its config at each token refresh, so root needs its own
        # copy. In the cache directory it outlives the job, for `restic-offsite`.
        rcloneConfigFile = "/var/cache/restic-backups-offsite/rclone.conf";
        backupPrepareCommand = ''
          install -m 600 ${
            (pkgs.formats.ini { }).generate "rclone.conf" { gdrive = gdrive.config; }
          } "$RCLONE_CONFIG"
          ${lib.concatLines (
            lib.mapAttrsToList (
              key: path: ''printf '%s = %s\n' ${key} "$(< ${path})" >> "$RCLONE_CONFIG"''
            ) gdrive.secrets
          )}
        '';
        initialize = true;
        paths = [ "/tank/backups" ];
        pruneOpts = [
          "--keep-daily 14"
          "--keep-monthly 12"
        ];
        checkOpts = [ "--read-data-subset=1%" ];
      };

      # Without this, a tank that fails to import leaves them on an empty directory
      # of the root pool.
      systemd.services =
        lib.genAttrs
          [
            "backup-vaultwarden"
            "postgresqlBackup-miniflux"
            "restic-backups-offsite"
          ]
          (_: {
            unitConfig.AssertPathIsMountPoint = "/tank/backups";
          });
    };
}
