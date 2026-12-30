# ssh and git signing read /run/agenix rather than a forwarded agent, which does
# not survive a detached zellij.
{
  den,
  nice,
  ...
}:
{
  den.aspects.nixos-server = {
    includes = with den.aspects; [
      tailscale
      mdns
    ];

    nixos = { pkgs, ... }: {
      services.openssh = {
        enable = true;
        settings.PermitRootLogin = "no";
        settings.PasswordAuthentication = false;
        # Only the keys declared below: anything that can write to a home could
        # otherwise add its own.
        authorizedKeysInHomedir = false;
      };

      nix.settings.allowed-users = [ "@wheel" ];
      security.sudo.execWheelOnly = true;

      # SAFETY: root has no password, so without these an emergency prompt refuses
      # everyone. Whoever is at the console can already edit the boot entry.
      boot.initrd.systemd.emergencyAccess = true;
      systemd.services.emergency.environment.SYSTEMD_SULOGIN_FORCE = "1";

      # Here and not in the tailscale aspect: nixps needs MagicDNS.
      services.tailscale.extraSetFlags = [ "--accept-dns=false" ];

      # systemd scores a user manager 100 and its units 200 toward the OOM killer,
      # against 0 for an SSH session, so an 11 MB service died before a 5 GB job.
      systemd.services."user@".serviceConfig = {
        OOMScoreAdjust = 0;
        # Lingering starts it at boot only: once killed it stayed down until a login.
        Restart = "on-failure";
        RestartSec = "30s";
      };
      systemd.user.settings.Manager.DefaultOOMScoreAdjust = 0;
      # It monitors nothing by default, and it kills whole cgroups: here an SSH
      # session with everything in it.
      systemd.oomd.enable = false;

      systemd.sleep.settings.Sleep.AllowSuspend = "no";

      virtualisation.podman = {
        enable = true;
        dockerCompat = false;
        defaultNetwork.settings.dns_enabled = true;
        autoPrune = {
          enable = true;
          # An image pinned by digest never counts as dangling, so without this
          # every bump leaves the old one behind.
          flags = [ "--all" ];
        };
      };

      environment.systemPackages = with pkgs; [
        skopeo
        podman-tui
        ghostty.terminfo
      ];
    };

    provides.to-users.includes = with den.aspects; [
      homelab
      server
      ssh-identities
      git-agentless-signing
    ];

    # SAFETY: scoped to jie, so a second user gets neither jie's credentials nor
    # the root-equivalent podman group.
    provides.${nice.user.name}.user = { osConfig, ... }: {
      # SAFETY: podman socket access is root-equivalent, which `wheel` already
      # grants on this box.
      extraGroups = [
        "media"
        "podman"
      ];
      # Keeps jie's user timers running with no login session open.
      linger = true;
      # Only seeds the password at account creation (mutable users). Rotate with
      # `passwd`, then re-encrypt the hash into secrets/users/jie-password-hash.age.
      hashedPasswordFile = osConfig.age.secrets.jie-password-hash.path;
      openssh.authorizedKeys.keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDxEzB8rb/S0bPaTymoXEj0OFj7FXy2XTapYXLJBMBkj"
      ];
    };
  };
}
