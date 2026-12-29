_: {
  den.aspects.desktop.noctalia.shell.homeManager = { pkgs, ... }: {
    # noctalia sets the desktop's color-scheme with `gsettings` or `dconf`,
    # whichever it finds, and a systemd unit's PATH promises neither.
    nice.noctalia.extraPackages = [ pkgs.dconf ];

    # noctalia sends READY=1, but home-manager's unit, unlike upstream's, does
    # not wait for it.
    systemd.user.services.noctalia.Service.Type = "notify";

    programs.noctalia = {
      enable = true;
      systemd.enable = true;

      # The settings GUI writes its overrides to a separate settings.toml, so a
      # read-only store symlink for this base config is fine.
      settings = {
        bar.main = {
          scale = 1.5;
          smart_auto_hide = true;
          reserve_space = false;
          start = [ "workspaces" ];
          center = [ "clock" ];
          end = [
            "media"
            "tray"
            "clipboard"
            "battery"
            "session"
          ];
        };

        shell = {
          # Without it, apps launched from noctalia are children of the service
          # and get killed whenever the unit restarts.
          launch_apps_as_systemd_services = true;

          # Nothing else on this machine provides a polkit agent; without one
          # every GUI privilege prompt fails instead of asking.
          polkit_agent = true;

          session = {
            actions = [
              {
                action = "lock";
                shortcut = "1";
              }
              {
                action = "logout";
                shortcut = "2";
              }
              {
                # SAFETY: the built-in suspend actions make noctalia skip its
                # lock before the next sleep. If the suspend fails, that next
                # sleep is an unlocked lid close.
                action = "lock_and_suspend";
                command = "${pkgs.systemd}/bin/systemctl sleep";
                shortcut = "3";
              }
              {
                action = "reboot";
                shortcut = "4";
              }
              {
                action = "shutdown";
                shortcut = "5";
                variant = "destructive";
              }
            ];
          };
        };

        lockscreen.enabled = true;

        idle = {
          pre_action_fade_seconds = 2.0;
          behavior = {
            lock = {
              enabled = true;
              timeout = 300;
              action = "lock";
            };
            "screen-off" = {
              enabled = true;
              timeout = 330;
              action = "screen_off";
            };
            sleep = {
              enabled = true;
              timeout = 600;
              action = "command";
              command = "${pkgs.systemd}/bin/systemctl sleep";
            };
          };
        };

        # noctalia cannot follow another source of light or dark, so it is the
        # source: it switches at sunrise and sunset, and the desktop's
        # color-scheme setting it writes is what every other app follows.
        location.auto_locate = true;

        theme = {
          mode = "auto";
          source = "builtin";
          builtin = "Catppuccin";

          # The built-in templates rewrite other apps' home-manager-owned config
          # files in place, failing the next activation with "would be
          # clobbered". Enabling one in the settings GUI overrides this.
          templates.builtin_ids = [ ];
        };
      };
    };

    home.packages = [ pkgs.papirus-icon-theme ];
  };
}
