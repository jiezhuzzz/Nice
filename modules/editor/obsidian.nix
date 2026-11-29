{
  den.aspects.obsidian.homeManager = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (config.nice.obsidian) zoom;
    configDir =
      if pkgs.stdenv.hostPlatform.isDarwin
      then "${config.home.homeDirectory}/Library/Application Support/obsidian"
      else "${config.xdg.configHome}/obsidian";
    # Must match the ID home-manager's programs.obsidian registers the vault
    # under: Obsidian names the vault's window-state file after it.
    vaultId = vault: builtins.substring 0 16 (builtins.hashString "md5" vault.target);
    vaults = lib.filter (vault: vault.enable) (lib.attrValues config.programs.obsidian.vaults);
  in {
    # Obsidian scales its window by 1.2^zoom, so 1 is 120%.
    options.nice.obsidian.zoom = lib.mkOption {
      type = lib.types.nullOr lib.types.number;
      default = null;
    };

    config = {
      catppuccin.obsidian.enable = true;
      # home-manager otherwise names the theme by reading manifest.json out of
      # the built port while evaluating, which needs a builder for the host's
      # platform. catppuccin merges this into the port rather than replacing it.
      catppuccin.sources.obsidian.manifestId = "Catppuccin";

      programs.obsidian = {
        enable = true;
        cli.enable = true;
        vaults.Research.target = "Obsidian/Research";
        defaultSettings.app = {
          settingsPopoutWindow = false;
          attachmentFolderPath = "Assets";
        };
        defaultSettings.communityPlugins = with pkgs; [
          obsidian-git
          templater-obsidian
          obsidian-iconic
        ];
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
          "templates"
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

      home.activation.obsidian-zoom = lib.mkIf (zoom != null) (lib.hm.dag.entryAfter ["writeBoundary"] (lib.concatMapStrings (vault:
        lib.hm.generators.mkImpureConfigMerger {
          inherit pkgs;
          format = "json";
          empty = "{}";
          jqOperation = "$dynamic * $static";
          path = "${configDir}/${vaultId vault}.json";
          staticSettings = pkgs.writeText "obsidian-zoom.json" (builtins.toJSON {inherit zoom;});
        })
      vaults));
    };
  };
}
