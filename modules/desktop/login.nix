{
  den.aspects.desktop.login.nixos = { config, ... }: {
    # The nixpkgs module owns the greetd plumbing, so this module must NOT
    # configure `services.greetd` by hand.
    services.displayManager.noctalia-greeter = {
      enable = true;

      extraArgs = [
        "--session"
        "niri"
      ];

      # Linked over /var/lib/noctalia-greeter/greeter.toml on every boot,
      # replacing whatever is there. Wallpaper and palette are omitted because
      # noctalia's "Sync Now" owns them.
      settings = {
        cursor = {
          theme = config.nice.theme.cursor.name;
          inherit (config.nice.theme.cursor) size;
          path = "${config.nice.theme.cursor.package}/share/icons";
        };
        keyboard.layout = "us";
        # Without it the greeter auto-scales from EDID DPI (~1.68 on eDP-1),
        # while niri runs the desktop at scale 1.
        output.scale = 1;
      };
    };
  };
}
