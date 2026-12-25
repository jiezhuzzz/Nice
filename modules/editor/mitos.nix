{
  flake-file.inputs.mitos = {
    url = "github:mitos-editor/mitos";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.aspects.mitos.homeManager =
    {
      config,
      inputs',
      lib,
      pkgs,
      ...
    }:
    let
      inherit (config.nice) theme;
      settings = {
        theme = theme.pair (variant: variant.slug);
        editor = {
          statusline.mode.color = true;
          soft-wrap.enable = true;
          rainbow-brackets.enable = true;
          lsp.document-highlight.auto-trigger = true;
          buffer-picker.start-position = "previous";
          completion.word.trigger-length = 4;
          # Hides only the modal: a workspace's .mitos config and git config
          # stay gated until `:workspace-trust`.
          workspace-trust.prompt = false;
        };
      };
    in
    {
      home.packages = [ inputs'.mitos.packages.default ];
      home.sessionVariables.EDITOR = "ms";
      home.shellAliases.hx = "ms";

      xdg.configFile = {
        "mitos/config.toml".source = (pkgs.formats.toml { }).generate "mitos-config.toml" settings;
      }
      // lib.concatMapAttrs (_: variant: {
        "mitos/themes/${variant.slug}.toml".source =
          "${config.catppuccin.sources.helix}/no_italics/catppuccin_${variant.flavor}.toml";
      }) theme.variants;
    };
}
