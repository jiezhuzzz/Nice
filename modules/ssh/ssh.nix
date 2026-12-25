{
  den.aspects.ssh.homeManager = {
    programs.ssh = {
      enable = true;
      enableDefaultConfig = false;
      # Chameleon can reclaim floating IPs, so the HostName of `uc` and `tacc`
      # changes between leases. The chameleon-cloud skill's
      # attach-floating-ips.sh writes it to these files.
      includes = [ "~/.ssh/chameleon-*" ];
      settings."*" = {
        ForwardAgent = false;
        AddKeysToAgent = "yes";
        Compression = false;
        ServerAliveInterval = 0;
        ServerAliveCountMax = 3;
        HashKnownHosts = false;
        UserKnownHostsFile = "~/.ssh/known_hosts";
        ControlMaster = "no";
        ControlPath = "~/.ssh/master-%r@%n:%p";
        ControlPersist = "no";
      };
      settings."github.com" = {
        HostName = "github.com";
        User = "git";
      };
      # Only Chameleon forwards the agent: forwarding elsewhere leaves a stale
      # $SSH_AUTH_SOCK when the session drops, which then hangs github auth.
      # The globs are each site's public floating IP subnet, so
      # `ssh cc@<floating-ip>` matches too.
      settings."tacc 129.114.108.* 129.114.109.*" = {
        User = "cc";
        ForwardAgent = true;
      };
      settings."10.52.*.*" = {
        User = "cc";
        ProxyJump = "tacc";
        ForwardAgent = true;
      };
      settings."uc 192.5.86.* 192.5.87.*" = {
        User = "cc";
        ForwardAgent = true;
      };
      settings."10.140.*.*" = {
        User = "cc";
        ProxyJump = "uc";
        ForwardAgent = true;
      };
    };
  };
}
