# UChicago ends a VPN session after a week and wants a person at the sign-in
# page, which the headless gateway cannot show. So the first `ssh uchicago`
# after that opens the page here and sends the new session to the gateway.
{ nice, ... }: {
  den.aspects.uchicago-vpn.homeManager =
    {
      lib,
      pkgs,
      ...
    }:
    let
      inherit (nice.facts) homelab uchicago;

      uchicago-vpn = pkgs.writeShellApplication {
        name = "uchicago-vpn";
        runtimeInputs = with pkgs; [
          anyconnect-login
          netcat
          openssh
        ];
        text = ''
          up() { nc -z -w 3 ${homelab} ${toString uchicago.port} 2>/dev/null; }
          up && exit

          state=$(ssh nixmachine systemctl --user show --property=ActiveState --value uchicago-vpn)
          if [[ $state == inactive || $state == failed ]]; then
            cookie=$(anyconnect-login ${uchicago.vpn})
            # shellcheck disable=SC2016
            ssh nixmachine '
              umask 077
              state=''${XDG_STATE_HOME:-$HOME/.local/state}/uchicago-vpn
              mkdir -p "$state"
              cat >"$state/cookie"
              systemctl --user restart uchicago-vpn
            ' <<<"$cookie"
          fi

          for _ in {1..20}; do
            up && exit
            sleep 0.5
          done
          echo "uchicago-vpn: the gateway did not connect; see 'journalctl --user -u uchicago-vpn' on ${homelab}" >&2
          exit 1
        '';
      };
    in
    {
      home.packages = [ uchicago-vpn ];

      programs.ssh.settings.uchicago-vpn.header =
        ''Match originalhost uchicago exec "${lib.getExe uchicago-vpn}"'';
    };
}
