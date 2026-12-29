{ den, ... }: {
  den.aspects.nixps = {
    includes = with den.aspects; [
      nixos-workstation
      laptop
      nixps._
    ];

    nixos = { pkgs, ... }: {
      environment.systemPackages = with pkgs; [
        wifitui
      ];

      swapDevices = [
        {
          device = "/swapfile";
          size = 32768;
        }
      ];

      services.automatic-timezoned.enable = true;
    };

    provides.to-users.homeManager = {
      programs.zed-editor.userSettings = {
        buffer_font_size = 18;
        ui_font_size = 20;
      };
      nice.obsidian.zoom = 1;
    };
  };
}
