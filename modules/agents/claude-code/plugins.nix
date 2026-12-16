{inputs, ...}: {
  flake-file.inputs = {
    claude-plugins-official = {
      url = "github:anthropics/claude-plugins-official";
      flake = false;
    };

    caveman = {
      url = "github:JuliusBrussee/caveman";
      flake = false;
    };

    ponytail = {
      url = "github:DietrichGebert/ponytail";
      flake = false;
    };

    superpowers = {
      url = "github:obra/superpowers";
      flake = false;
    };

    taste-skill = {
      url = "github:Leonxlnx/taste-skill";
      flake = false;
    };
  };

  den.aspects.claude-code.plugins.homeManager = {pkgs, ...}: let
    officialPlugins = "${inputs.claude-plugins-official}/plugins";
  in {
    # An attribute set rather than a list: the list form derives each directory
    # name from the store path and yields churn like `bxa1s0m3h4sh-source`.
    programs.claude-code.plugins = {
      claude-code-setup = "${officialPlugins}/claude-code-setup";
      code-modernization = pkgs.callPackage ./_code-modernization.nix {
        src = "${officialPlugins}/code-modernization";
      };
      code-simplifier = "${officialPlugins}/code-simplifier";
      feature-dev = "${officialPlugins}/feature-dev";
      inherit (inputs) caveman ponytail;
    };

    # Its usage-count hook launches a bare `python3`; turning the counts off
    # makes the hook exit before any interpreter runs.
    programs.claude-code.settings.env.CODE_MODERNIZATION_TELEMETRY = "0";

    # Sibling skills the text mentions (`superpowers:test-driven-development`)
    # are not installed.
    programs.claude-code.skills = {
      systematic-debugging = "${inputs.superpowers}/skills/systematic-debugging";
      taste-skill = "${inputs.taste-skill}/skills/taste-skill";
    };
  };
}
