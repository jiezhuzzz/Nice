{
  den.aspects.desktop.noctalia.ddcutil = {
    nixos.hardware.i2c.enable = true;
    user.extraGroups = [ "i2c" ];

    homeManager = { pkgs, ... }: {
      nice.noctalia.extraPackages = [ pkgs.ddcutil ];
      home.packages = [ pkgs.ddcutil ];

      programs.noctalia.settings.brightness.enable_ddcutil = true;
    };
  };
}
