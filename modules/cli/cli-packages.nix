{
  den.aspects.cli-packages.homeManager = { pkgs, ... }: {
    home.packages = with pkgs; [
      ast-grep
      lazyrsync
      nil
      rsync
      yubikey-manager
    ];
  };
}
