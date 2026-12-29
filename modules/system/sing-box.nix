# Whole-system proxy that turns itself on in mainland China and Hong Kong. Every
# network change restarts the service, which looks up the country while its own
# tunnel is down and carries on only there. `sudo sing-box-tun` runs it
# anywhere until Ctrl-C.
#
# The upstream is the outbound tagged `proxy` in secrets/sing-box/outbound.age,
# a sing-box config fragment. While that outbound is `direct`, the service stays
# off and looks nothing up.
{ lib, ... }:
let
  shared =
    { config, pkgs, ... }:
    let
      settings = (pkgs.formats.json { }).generate "sing-box.json" {
        log.level = "warn";
        inbounds = [
          {
            type = "tun";
            address = [
              "172.19.0.1/30"
              "fdfe:dcba:9876::1/126"
            ];
            auto_route = true;
            # The tailnet, which has its own routes.
            route_exclude_address = [
              "100.64.0.0/10"
              "fd7a:115c:a1e0::/48"
            ];
            # The other stacks accept TCP on a kernel socket, which the NixOS
            # firewall drops.
            stack = "gvisor";
          }
        ];
        outbounds = [
          {
            type = "direct";
            tag = "direct";
          }
        ];
        dns.servers = [
          {
            type = "https";
            tag = "remote";
            server = "1.1.1.1";
            detour = "proxy";
          }
          # Finds the upstream itself, so it has to answer inside China.
          {
            type = "udp";
            tag = "bootstrap";
            server = "223.5.5.5";
          }
        ];
        route = {
          auto_detect_interface = true;
          default_domain_resolver = "bootstrap";
          final = "proxy";
          rules = [
            {
              ip_is_private = true;
              outbound = "direct";
            }
            {
              process_name = "io.tailscale.ipn.macsys.network-extension";
              outbound = "direct";
            }
            { action = "sniff"; }
            {
              domain_suffix = [
                # iCloud Private Relay's ingress.
                "mask.icloud.com"
                "mask-h2.icloud.com"
                "mask-api.icloud.com"
                "uchicago.edu"
              ];
              outbound = "direct";
            }
          ];
        };
      };
    in
    {
      outbound = config.age.secrets.sing-box-outbound.path;
      run = "${lib.getExe pkgs.sing-box} run -c ${settings} -c";
      wanted = lib.getExe (
        pkgs.writeShellApplication {
          name = "sing-box-wanted";
          runtimeInputs = with pkgs; [
            coreutils
            curl
            jq
          ];
          text = ''
            jq --exit-status 'any(.outbounds[]; .tag == "proxy" and .type != "direct")' "$1" >/dev/null
            # A captive portal gives no answer until someone signs in to it.
            until trace=$(curl --silent --fail --max-time 10 https://www.cloudflare.com/cdn-cgi/trace); do
              sleep 10
            done
            [[ $trace =~ loc=(CN|HK) ]]
          '';
        }
      );
    };
in
{
  den.aspects.sing-box = {
    nixos =
      { config, pkgs, ... }:
      let
        inherit (shared { inherit config pkgs; }) outbound run wanted;
      in
      {
        # Splits DNS per link: ts.net to Tailscale, the rest to sing-box.
        services.resolved.enable = true;

        services.sing-box.enable = true;
        systemd.services.sing-box = {
          wantedBy = lib.mkForce [ ];
          serviceConfig = {
            LoadCredential = "outbound.json:${outbound}";
            ExecCondition = "${wanted} %d/outbound.json";
            ExecStart = lib.mkForce [
              ""
              "${run} %d/outbound.json"
            ];
            TimeoutStartSec = "infinity";
          };
        };

        networking.networkmanager.dispatcherScripts = [
          {
            source = pkgs.writeShellScript "sing-box" ''
              # The tunnels of sing-box and Tailscale count as external.
              if [[ $2 == up && -z $CONNECTION_EXTERNAL ]]; then
                ${pkgs.systemd}/bin/systemctl restart --no-block sing-box
              fi
            '';
          }
        ];

        environment.systemPackages = [
          (pkgs.writeShellApplication {
            name = "sing-box-tun";
            text = "exec ${run} ${outbound}";
          })
        ];
      };

    darwin =
      { config, pkgs, ... }:
      let
        inherit (shared { inherit config pkgs; }) outbound run wanted;

        # sing-box sets no DNS server on macOS. This one outranks Tailscale's for
        # everything but the tailnet's own domains, and no saved setting changes.
        sing-box-tun = pkgs.writeShellApplication {
          name = "sing-box-tun";
          text = ''
            dns=State:/Network/Service/sing-box/DNS
            trap 'kill %1 2>/dev/null || true; wait; /usr/sbin/scutil <<<"remove $dns"' EXIT
            trap exit HUP INT TERM

            ${run} ${outbound} &
            /usr/sbin/scutil <<EOF
            d.init
            d.add ServerAddresses * 172.19.0.2
            d.add SupplementalMatchDomains * ""
            d.add SupplementalMatchOrder # 1
            set $dns
            EOF
            wait %1
          '';
        };

        # launchd starts this again whenever it exits.
        sing-box-auto = pkgs.writeShellApplication {
          name = "sing-box-auto";
          text = ''
            trap 'jobs -p | xargs kill 2>/dev/null || true; wait' EXIT
            trap exit TERM

            # At boot, agenix may still be decrypting it.
            test -e ${outbound}
            /usr/bin/notifyutil -1 com.apple.system.config.network_change.nwi &
            if ${wanted} ${outbound}; then
              ${lib.getExe sing-box-tun} &
            fi
            wait -n
          '';
        };
      in
      {
        launchd.daemons.sing-box = {
          command = lib.getExe sing-box-auto;
          serviceConfig = {
            KeepAlive = true;
            StandardErrorPath = "/var/log/sing-box.log";
          };
        };

        environment.systemPackages = [ sing-box-tun ];
      };
  };
}
