{
  den.aspects.obsidian.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (config.nice.obsidian) zoom;
      configDir =
        if pkgs.stdenv.hostPlatform.isDarwin then
          "${config.home.homeDirectory}/Library/Application Support/obsidian"
        else
          "${config.xdg.configHome}/obsidian";
      # Must match the ID home-manager's programs.obsidian registers the vault
      # under: Obsidian names the vault's window-state file after it.
      vaultId = vault: builtins.substring 0 16 (builtins.hashString "md5" vault.target);
      vaults = lib.filter (vault: vault.enable) (lib.attrValues config.programs.obsidian.vaults);

      inherit (config.nice.theme) variants;
      palette = lib.importJSON "${config.catppuccin.sources.palette}/palette.json";
      colors = variant: palette.${variant.flavor}.colors;
      rgb = color: "${toString color.rgb.r}, ${toString color.rgb.g}, ${toString color.rgb.b}";
      hsl = name: color: {
        "${name}-h" = toString color.hsl.h;
        "${name}-s" = "${toString (color.hsl.s * 100)}%";
        "${name}-l" = "${toString (color.hsl.l * 100)}%";
      };
      rule = selector: properties: ''
        ${selector} {
        ${lib.concatStrings (lib.mapAttrsToList (name: value: "  --${name}: ${value};\n") properties)}}
      '';
    in
    {
      # Obsidian scales its window by 1.2^zoom, so 1 is 120%.
      options.nice.obsidian.zoom = lib.mkOption {
        type = lib.types.nullOr lib.types.number;
        default = null;
      };

      config = {
        programs.obsidian = {
          enable = true;
          cli.enable = true;
          vaults.Research.target = "Obsidian/Research";
          vaults.Tech.target = "Obsidian/Tech";
          defaultSettings.app = {
            settingsPopoutWindow = false;
            attachmentFolderPath = "./";
            userIgnoreFilters = [ "Templates/" ];
          };
          defaultSettings.communityPlugins = with pkgs; [
            obsidian-git
            templater-obsidian
            obsidian-iconic
            obsidian-admonition
            {
              pkg = obsidian-minimal-settings;
              settings = {
                lightScheme = "minimal-catppuccin-light";
                darkScheme = "minimal-catppuccin-dark";
                lineWidth = 50;
                lineWidthWide = 80;
                tableWidth = "table-wide";
                imgWidth = "img-wide";
              };
            }
          ];
          defaultSettings.themes = [ pkgs.obsidian-minimal ];
          # Listing a command here replaces its default hotkeys.
          defaultSettings.hotkeys = {
            "app:go-back" = [
              {
                modifiers = [ "Mod" ];
                key = "[";
              }
            ];
            "app:go-forward" = [
              {
                modifiers = [ "Mod" ];
                key = "]";
              }
            ];
          };
          defaultSettings.corePlugins = [
            "backlink"
            "bases"
            "bookmarks"
            "command-palette"
            "editor-status"
            "file-explorer"
            "file-recovery"
            "global-search"
            "note-composer"
            "outgoing-link"
            "outline"
            "page-preview"
            "properties"
            "switcher"
            "tag-pane"
            {
              name = "templates";
              settings.folder = "Templates";
            }
            "word-count"
          ];
          # Obsidian sizes a Bases column with no saved columnSize to its widest
          # value, clamped between these two unitless pixel counts (default 40
          # and 300).
          defaultSettings.cssSnippets = [
            {
              name = "bases-autofit";
              text = ''
                body {
                  --bases-table-column-max-width: 100000;
                }
              '';
            }
            # Minimal's Catppuccin scheme is Latte and Frappé with a rosewater
            # accent. This swaps in nice.theme's flavors and accent, giving each
            # color the role Minimal's catppuccin.scss gives its Frappé one.
            {
              name = "minimal-catppuccin";
              text =
                let
                  dark = colors variants.dark;
                in
                rule ".theme-light.minimal-catppuccin-light" (
                  hsl "accent" (colors variants.light).${variants.light.accent}
                )
                + rule ".theme-dark.minimal-catppuccin-dark" (
                  hsl "base" dark.base
                  // hsl "accent" dark.${variants.dark.accent}
                  // {
                    bg1 = dark.base.hex;
                    bg2 = dark.crust.hex;
                    bg3 = "rgba(${rgb dark.overlay0}, 0.25)";
                    ui1 = dark.surface0.hex;
                    ui2 = dark.surface1.hex;
                    ui3 = dark.surface2.hex;
                    tx1 = dark.text.hex;
                    tx2 = dark.subtext0.hex;
                    tx3 = dark.overlay1.hex;
                    sp1 = dark.crust.hex;
                    hl1 = "rgba(${rgb dark.surface2}, 0.5)";
                  }
                  //
                    lib.concatMapAttrs
                      (name: color: {
                        "color-${name}" = dark.${color}.hex;
                        "color-${name}-rgb" = rgb dark.${color};
                      })
                      {
                        red = "maroon";
                        orange = "peach";
                        yellow = "yellow";
                        green = "green";
                        cyan = "teal";
                        blue = "blue";
                        purple = "mauve";
                        pink = "pink";
                      }
                );
            }
            {
              name = "hide-vault-profile";
              text = ''
                body {
                  --vault-profile-display: none;
                }
              '';
            }
            {
              name = "hide-tab-list";
              text = ''
                .mod-root .workspace-tab-header-tab-list {
                  display: none;
                }
              '';
            }
          ];
          defaultSettings.appearance = {
            theme = "system";
            baseFontSize = 16;
            interfaceFontFamily = "Noto Sans,Source Han Sans SC";
            textFontFamily = "Noto Sans,Source Han Sans SC";
            monospaceFontFamily = "JetBrainsMonoNL Nerd Font,Noto Sans Mono CJK SC";
            showRibbon = false;
            showViewHeader = false;
          };
        };

        home.activation.obsidian-zoom = lib.mkIf (zoom != null) (
          lib.hm.dag.entryAfter [ "writeBoundary" ] (
            lib.concatMapStrings (
              vault:
              lib.hm.generators.mkImpureConfigMerger {
                inherit pkgs;
                format = "json";
                empty = "{}";
                jqOperation = "$dynamic * $static";
                path = "${configDir}/${vaultId vault}.json";
                staticSettings = pkgs.writeText "obsidian-zoom.json" (builtins.toJSON { inherit zoom; });
              }
            ) vaults
          )
        );
      };
    };
}
