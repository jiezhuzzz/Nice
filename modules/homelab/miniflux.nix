{ nice, ... }: {
  den.aspects.homelab.miniflux.nixos = { config, lib, ... }: {
    nice.web.services.miniflux = {
      port = 8086;
      order = 90;
      # SAFETY: no +/- prefix means *set*, so a client's own X-Auth-User is
      # replaced, not appended.
      proxyDirectives = "header_up X-Auth-User ${nice.user.name}";
      tile = {
        title = "Miniflux";
        icon = "di:miniflux";
      };
    };

    services.miniflux = {
      enable = true;
      adminCredentialsFile = config.age.secrets.miniflux-admin-credentials.path;

      config = {
        LISTEN_ADDR = "127.0.0.1:${toString config.nice.web.services.miniflux.port}";
        BASE_URL = config.nice.web.services.miniflux.url;
        AUTH_PROXY_HEADER = "X-Auth-User";
        TRUSTED_REVERSE_PROXY_NETWORKS = "127.0.0.1/32";
        # Lets rsshub.nix be subscribed to, at the cost of miniflux's SSRF guard.
        FETCHER_ALLOW_PRIVATE_NETWORKS = "1";
      };
    };

    services.postgresqlBackup = {
      enable = true;
      databases = [ "miniflux" ];
      location = "/tank/backups/postgresql";
      compression = "zstd";
      # Before the off-site job at midnight.
      startAt = "23:15";
    };

    # Every glibc update can change the sort order that text indexes rely on, and
    # until they are rebuilt each connection logs a warning.
    systemd.services.postgresql-setup.script = lib.mkAfter ''
      for db in $(psql -tAc "SELECT datname FROM pg_database WHERE datallowconn AND datcollversion IS DISTINCT FROM pg_database_collation_actual_version(oid)"); do
        psql -v ON_ERROR_STOP=1 -d "$db" -c "REINDEX DATABASE \"$db\"" -c "ALTER DATABASE \"$db\" REFRESH COLLATION VERSION" || echo "collation refresh failed: $db" >&2
      done
    '';
  };
}
