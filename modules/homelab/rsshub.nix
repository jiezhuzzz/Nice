# SAFETY: no firewall port. RSSHub has no auth and every route fetches an
# arbitrary upstream, so a LAN port would be a free fetch proxy.
{
  den.aspects.homelab.rsshub.nixos = { config, ... }: {
    nice.web.services.rsshub = {
      port = 1200;
      order = 100;
      # dashboard-icons has no SVG for this one, and glance defaults to .svg.
      tile = {
        title = "RSSHub";
        icon = "di:rsshub.png";
      };
    };

    services.rsshub = {
      enable = true;
      settings.PORT = config.nice.web.services.rsshub.port;
    };

    systemd.services.rsshub.serviceConfig = {
      CapabilityBoundingSet = "";
      LockPersonality = true;
      PrivateDevices = true;
      ProtectClock = true;
      ProtectHostname = true;
      ProtectKernelLogs = true;
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
        "AF_NETLINK"
        "AF_UNIX"
      ];
      RestrictNamespaces = true;
      RestrictRealtime = true;
      SystemCallArchitectures = "native";
      # Node calls fchown when it copies a file, and V8 uses memory protection keys.
      SystemCallFilter = [
        "@system-service"
        "@pkey"
        "~@privileged"
        "@chown"
      ];
    };
  };
}
