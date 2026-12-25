{ nice, ... }: {
  den.aspects.ssh-identities.homeManager =
    { osConfig, ... }:
    let
      identity = secret: {
        IdentityFile = osConfig.age.secrets.${secret}.path;
        IdentitiesOnly = true;
      };
      # A stale forwarded $SSH_AUTH_SOCK makes every `git@github.com` operation
      # hang instead of using the key.
      forge = identity "github-ssh-key" // {
        IdentityAgent = "none";
      };
      chameleon = identity "chameleon-ssh-key";
      lab = identity "lab-ssh-key";
      home = identity "home-ssh-key" // {
        User = nice.user.name;
      };
    in
    {
      programs.ssh.settings = {
        "github.com" = forge;
        "tacc 129.114.108.* 129.114.109.*" = chameleon;
        "10.52.*.*" = chameleon;
        "uc 192.5.86.* 192.5.87.*" = chameleon;
        "10.140.*.*" = chameleon;
        uchicago = lab // {
          HostName = nice.facts.homelab;
          Port = nice.facts.uchicago.port;
          HostKeyAlias = nice.facts.uchicago.host;
          User = "jiezhu";
        };
        "goku vegeta" = lab // {
          ProxyJump = "uchicago";
          User = "jiezzz";
        };
        nixmachine = home // {
          HostName = nice.facts.homelab;
        };
        "192.168.86.*" = home;
      };
    };
}
