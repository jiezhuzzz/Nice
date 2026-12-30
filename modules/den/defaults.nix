{
  den,
  lib,
  ...
}:
let
  # llm-agents' cache. It serves a build only while llm-agents' locked nixpkgs
  # yields the same derivation as ours, since llm-agents follows our nixpkgs.
  numtideCache = {
    extra-substituters = [ "https://cache.numtide.com" ];
    extra-trusted-public-keys = [ "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=" ];
  };
in
{
  den.systems = [
    "x86_64-linux"
    "aarch64-darwin"
  ];

  den.default = {
    nixos = { config, pkgs, ... }: {
      system.stateVersion = lib.mkDefault "26.05";

      nix.settings = {
        experimental-features = [
          "nix-command"
          "flakes"
        ];
      }
      // numtideCache;
      nix.channel.enable = false;

      # Keeps every generation the boot menu lists. `nix-collect-garbage -d` does not.
      programs.nh.clean = {
        enable = true;
        extraArgs = "--keep ${toString config.boot.loader.systemd-boot.configurationLimit} --keep-since 14d --no-gcroots";
      };

      programs.nix-ld.enable = true;

      # lanzaboote (nixps) also reads this: its configurationLimit defaults to it.
      boot.loader.systemd-boot.configurationLimit = 5;
      boot.loader.efi.canTouchEfiVariables = true;

      environment.systemPackages = with pkgs; [
        git
        jq
        wget
      ];
    };

    darwin = {
      system.stateVersion = lib.mkDefault 6;

      # Determinate Nix owns /etc/nix/nix.conf and leaves nix.settings unused
      # (nix.enable = false); its daemon reads extra settings only from here.
      environment.etc."nix/nix.custom.conf".text = lib.generators.toKeyValue {
        mkKeyValue = lib.generators.mkKeyValueDefault { mkValueString = lib.concatStringsSep " "; } " = ";
      } numtideCache;
    };

    os.home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
    };

    homeManager.home = {
      stateVersion = lib.mkDefault "26.05";

      # noctalia's theme templates `sed -i` over ~/.config/ghostty/config, which
      # otherwise fails the whole switch with "would be clobbered". Activation
      # still fails if the .bak name is itself taken.
      backupFileExtension = "bak";
    };

    includes = [ den.batteries."inputs'" ];
  };

  den.schema.user.classes = lib.mkDefault [ "homeManager" ];

  den.schema.host.includes = [
    den.batteries.hostname
    den.batteries.mutual-provider
    ({ host, ... }: { darwin.networking.computerName = host.hostName; })
  ];
}
