{
  den,
  lib,
  nice,
  ...
}: let
  # llm-agents' cache. It serves a build only while llm-agents' locked nixpkgs
  # yields the same derivation as ours, since llm-agents follows our nixpkgs.
  numtideCache = {
    extra-substituters = ["https://cache.numtide.com"];
    extra-trusted-public-keys = ["niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="];
  };
in {
  den.systems = ["x86_64-linux" "aarch64-darwin"];

  den.default = {
    nixos = {pkgs, ...}: {
      system.stateVersion = lib.mkDefault "26.05";

      time.timeZone = lib.mkDefault nice.facts.location.timeZone;

      nix.settings = {experimental-features = ["nix-command" "flakes"];} // numtideCache;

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
      environment.etc."nix/nix.custom.conf".text =
        lib.generators.toKeyValue {
          mkKeyValue = lib.generators.mkKeyValueDefault {mkValueString = lib.concatStringsSep " ";} " = ";
        }
        numtideCache;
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

    includes = [den.batteries."inputs'"];
  };

  den.schema.user.classes = lib.mkDefault ["homeManager"];

  den.schema.host.includes = [
    den.batteries.hostname
    den.batteries.mutual-provider
    ({host, ...}: {darwin.networking.computerName = host.hostName;})
  ];
}
