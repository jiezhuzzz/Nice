# Whole-system tunnel that is always up. It drops ads everywhere and picks a
# mode by location: every network change restarts the service, which looks up the
# country while its own tunnel is down. In mainland China, Hong Kong and Macau it
# runs `abroad`, where all but Chinese sites go through nodes abroad. Anywhere
# else it runs `china`, where a few Chinese services go through nodes in China.
#
# The nodes stay out of this repo, in /var/lib/sing-box/<mode>.json on each
# machine: a sing-box config fragment whose outbound tagged `proxy` picks among
# them. Without that file, what they would carry goes direct.
{ lib, ... }:
let
  shared =
    pkgs:
    let
      json = pkgs.formats.json { };

      ads = "geosite-category-ads-all";
      chineseSites = [
        "geosite-cn"
        "geoip-cn"
      ];
      chineseServices = [
        {
          rule_set = [
            "geosite-category-entertainment-cn"
            "geosite-category-media-cn"
          ];
        }
        {
          domain_suffix = [
            "music.126.net"
            "music.163.com"
            "v.qq.com"
            "video.qq.com"
          ];
        }
      ];

      modes = {
        abroad = {
          ruleSets = chineseSites;
          remote.detour = "proxy";
          dnsServers = [ ];
          dnsRules = [
            {
              rule_set = "geosite-cn";
              server = "bootstrap";
            }
          ];
          rules = [
            {
              rule_set = chineseSites;
              outbound = "direct";
            }
          ];
          final = "proxy";
        };

        china = {
          ruleSets = lib.concatMap (service: service.rule_set or [ ]) chineseServices;
          remote = { };
          # Asked from inside China, so that it names servers there.
          dnsServers = [
            {
              type = "tcp";
              tag = "china";
              server = "223.5.5.5";
              detour = "proxy";
            }
          ];
          dnsRules = map (service: service // { server = "china"; }) chineseServices;
          rules = map (service: service // { outbound = "proxy"; }) chineseServices;
          final = "direct";
        };
      };

      settings = mode: {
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
        dns = {
          servers = [
            (
              {
                type = "https";
                tag = "remote";
                server = "1.1.1.1";
              }
              // mode.remote
            )
            # Finds the upstream itself, so it has to answer inside China.
            {
              type = "udp";
              tag = "bootstrap";
              server = "223.5.5.5";
            }
          ]
          ++ mode.dnsServers;
          rules = [
            # The reject action goes silent after 50 rejects in 30 seconds, which
            # systemd-resolved would take for a dead server.
            {
              rule_set = ads;
              action = "predefined";
              rcode = "NXDOMAIN";
            }
            # The tunnel accepts IPv6 even where the network has none, so an app
            # would never fall back to IPv4.
            {
              query_type = [ "AAAA" ];
              action = "predefined";
            }
          ]
          ++ mode.dnsRules;
        };
        route = {
          auto_detect_interface = true;
          default_domain_resolver = "bootstrap";
          inherit (mode) final;
          rule_set = map (
            tag:
            let
              source = if lib.hasPrefix "geoip-" tag then pkgs.sing-geoip else pkgs.sing-geosite;
            in
            {
              type = "local";
              inherit tag;
              path = "${source}/share/sing-box/rule-set/${tag}.srs";
            }
          ) ([ ads ] ++ mode.ruleSets);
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
              rule_set = ads;
              action = "reject";
            }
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
          ]
          ++ mode.rules;
        };
      };

      configs = pkgs.linkFarm "sing-box-config" (
        lib.mapAttrs (name: mode: json.generate "sing-box-${name}.json" (settings mode)) modes
      );

      noNodes = json.generate "sing-box-no-nodes.json" {
        outbounds = [
          {
            type = "direct";
            tag = "proxy";
            # sing-box refuses to send DNS through a direct outbound that sets
            # no option.
            connect_timeout = "5s";
          }
        ];
      };
    in
    {
      pickMode = lib.getExe (
        pkgs.writeShellApplication {
          name = "sing-box-pick-mode";
          runtimeInputs = with pkgs; [
            coreutils
            curl
          ];
          text = ''
            # A captive portal gives no answer until someone signs in to it.
            until trace=$(curl --silent --fail --max-time 10 https://www.cloudflare.com/cdn-cgi/trace); do
              sleep 10
            done
            if [[ $trace =~ loc=(CN|HK|MO) ]]; then
              echo abroad
            else
              echo china
            fi
          '';
        }
      );

      run = lib.getExe (
        pkgs.writeShellApplication {
          name = "sing-box-run";
          runtimeInputs = [ pkgs.sing-box ];
          text = ''
            nodes=/var/lib/sing-box/$1.json
            [[ -e $nodes ]] || nodes=${noNodes}
            exec sing-box run -c "${configs}/$1" -c "$nodes"
          '';
        }
      );
    };
in
{
  den.aspects.sing-box = {
    nixos =
      { pkgs, ... }:
      let
        inherit (shared pkgs) pickMode run;
      in
      {
        # Splits DNS per link: ts.net to Tailscale, the rest to sing-box.
        services.resolved.enable = true;

        services.sing-box.enable = true;
        systemd.services.sing-box = {
          wantedBy = lib.mkForce [ ];
          serviceConfig.ExecStart = lib.mkForce [
            ""
            (pkgs.writeShellScript "sing-box-auto" ''exec ${run} "$(${pickMode})"'')
          ];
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
      };

    darwin =
      { pkgs, ... }:
      let
        inherit (shared pkgs) pickMode run;

        # launchd starts this again whenever it exits.
        sing-box-auto = pkgs.writeShellApplication {
          name = "sing-box-auto";
          text = ''
            dns=State:/Network/Service/sing-box/DNS
            # A killed run leaves its DNS server behind, and the lookup needs DNS.
            /usr/sbin/scutil <<<"remove $dns" || true
            trap 'jobs -p | xargs kill 2>/dev/null || true; wait; /usr/sbin/scutil <<<"remove $dns"' EXIT
            trap exit TERM

            /usr/bin/notifyutil -1 com.apple.system.config.network_change.nwi &
            mode=$(${pickMode})
            ${run} "$mode" &
            # sing-box sets no DNS server on macOS. This one outranks Tailscale's for
            # everything but the tailnet's own domains, and no saved setting changes.
            /usr/sbin/scutil <<EOF
            d.init
            d.add ServerAddresses * 172.19.0.2
            d.add SupplementalMatchDomains * ""
            d.add SupplementalMatchOrder # 1
            set $dns
            EOF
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
      };
  };
}
