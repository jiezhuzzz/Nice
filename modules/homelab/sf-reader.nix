# Not a flake input: the repository is private, so nothing without jie's GitHub key,
# root included, could fetch it. After changing the reader:
# nix build ~/Repos/software-foundation -o ~/.local/state/sf-reader/current
# systemctl --user restart sf-reader
{
  den.aspects.homelab.sf-reader = {
    nixos.nice.web.services.sf = {
      port = 4321;
      order = 70;
    };

    homeManager =
      { config, osConfig, ... }:
      let
        inherit (osConfig.nice.web.services) sf;
        state = "${config.xdg.stateHome}/sf-reader";
      in
      {
        systemd.user.services.sf-reader = {
          Unit.Description = "Software Foundations reader";
          Service = {
            ExecStart = "${state}/current/bin/sf-reader --port ${toString sf.port} --no-open --origin ${sf.url} --data ${state}/sf";
            Restart = "on-failure";
          };
          Install.WantedBy = [ "default.target" ];
        };
      };
  };
}
