# The campus VPN, held once for every host. openconnect hands its packets to
# ocproxy instead of a network interface, so no host gets a route or DNS server
# that Tailscale or iCloud Private Relay would have to compete with.
{ nice, ... }: {
  den.aspects.homelab.uchicago.homeManager =
    {
      lib,
      pkgs,
      ...
    }:
    let
      inherit (nice.facts) uchicago;
      port = toString uchicago.port;
      cookie = "%S/uchicago-vpn/cookie";
      # SAFETY: -g listens on every interface, and the firewall opens the port to
      # the tailnet alone. Behind it is only the sshd of uchicago.host.
      forward = "${pkgs.ocproxy}/bin/ocproxy -g -L ${port}:${uchicago.host}:22";
    in
    {
      # Without MagicDNS this host cannot resolve its own tailnet name.
      programs.ssh.settings.uchicago.HostName = lib.mkForce "127.0.0.1";

      systemd.user = {
        services.uchicago-vpn = {
          Unit = {
            Description = "UChicago VPN";
            ConditionPathExists = cookie;
          };
          Service = {
            StandardInput = "file:${cookie}";
            ExecStart = lib.escapeShellArgs [
              (lib.getExe pkgs.openconnect)
              "--non-inter"
              "--cookie-on-stdin"
              "--script-tun"
              "--script=${forward}"
              uchicago.vpn
            ];
            # SIGTERM would log the session off and void the cookie.
            KillSignal = "SIGHUP";
            KillMode = "mixed";
            Restart = "always";
            RestartSec = 10;
            # The gateway rejected the cookie: only a new sign-in helps.
            RestartPreventExitStatus = 2;
          };
          Install.WantedBy = [ "default.target" ];
        };

        # The gateway ends a session that carries no traffic for four hours.
        services.uchicago-vpn-keepalive = {
          Unit.Description = "Keep the UChicago VPN session from idling out";
          Service = {
            Type = "oneshot";
            ExecStart = "-${lib.getExe pkgs.netcat} -z 127.0.0.1 ${port}";
          };
        };

        timers.uchicago-vpn-keepalive = {
          Timer.OnCalendar = "hourly";
          Install.WantedBy = [ "timers.target" ];
        };
      };
    };
}
