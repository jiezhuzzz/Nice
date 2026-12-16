{
  inputs,
  nice,
  ...
}: {
  den.aspects.codex.homeManager = {
    config,
    inputs',
    lib,
    pkgs,
    ...
  }: let
    codex = lib.getExe' config.programs.codex.package "codex";
    codexHome = "${config.xdg.configHome}/codex";
    # Codex has no family alias like Claude Code's `opus`, so this picks the
    # newest Astra in the catalog bundled with the pinned Codex.
    bundledModels = lib.importJSON (pkgs.runCommand "codex-bundled-models.json" {} ''
      HOME=$TMPDIR CODEX_HOME=$TMPDIR ${codex} debug models --bundled > $out
    '');
    astraVersions = map lib.head (lib.remove null (map (model: builtins.match "gpt-([0-9.]+)-astra" model.slug) bundledModels.models));
    latestAstra = "gpt-${lib.last (lib.sort lib.versionOlder astraVersions)}-astra";
    marketplaceName = "nice";
    plugins = {
      ponytail = "${inputs.ponytail}";
      caveman = "${inputs.caveman}/plugins/caveman";
      taste-skill = "${inputs.taste-skill}";
    };
    # `programs.codex.plugins` is unusable here: with preferXdgDirectories its
    # marketplace paths start `.//`, which Codex rejects, and Codex ignores a
    # plugin whose cache entry is a symlink rather than a copy.
    marketplace = pkgs.linkFarm "codex-${marketplaceName}-marketplace" (plugins
      // {
        ".agents/plugins/marketplace.json" = pkgs.writeText "marketplace.json" (builtins.toJSON {
          name = marketplaceName;
          plugins =
            lib.mapAttrsToList (name: _: {
              inherit name;
              source = {
                source = "local";
                path = "./${name}";
              };
              policy = {
                installation = "AVAILABLE";
                authentication = "ON_INSTALL";
              };
              category = "Productivity";
            })
            plugins;
        });
      });
  in {
    programs.codex = {
      enable = true;
      package = inputs'.llm-agents.packages.codex;
      context = nice.agents.context;
      # Codex records `/hooks` trust in config.toml, so it must stay writable.
      mutableSettings = true;
      marketplaces.${marketplaceName} = marketplace;
      settings = {
        model = latestAstra;
        model_reasoning_effort = "xhigh";
        approval_policy = "on-request";
        sandbox_mode = "workspace-write";
        approvals_reviewer = "auto_review";
        check_for_update_on_startup = false;
        file_opener = "none";
        tui = {
          status_line = ["model-with-reasoning" "current-dir" "git-branch" "context-used" "estimated-thread-cost"];
          status_line_use_colors = true;
          terminal_title = ["project-name" "run-state"];
        };
        plugins = lib.mapAttrs' (name: _: lib.nameValuePair "${name}@${marketplaceName}" {enabled = true;}) plugins;
      };
      # Caveman's Codex plugin ships no hooks; upstream's installer adds this
      # one separately. Codex keys hook trust to the command string, so it
      # avoids store paths to survive input bumps without re-trusting.
      hooks.SessionStart = [
        {
          matcher = "startup|resume|clear|compact";
          hooks = [
            {
              type = "command";
              command = "node ${codexHome}/caveman/.codex/codex-sessionstart.js";
              timeout = 5;
              statusMessage = "Loading caveman mode";
            }
          ];
        }
      ];
    };

    xdg.configFile = {
      "codex/caveman".source = inputs.caveman;
      # Caveman's Codex plugin bundles only its voice skills; `programs.codex.skills`
      # would resolve to `/.config/codex/skills` under preferXdgDirectories.
      "codex/skills/safe-refactor".source = "${inputs.caveman}/skills/safe-refactor";
    };

    home.activation.codexPlugins = lib.hm.dag.entryAfter ["codexMutableSettings"] ''
      export CODEX_HOME=${lib.escapeShellArg codexHome}
      ${lib.concatMapStringsSep "\n" (name: ''
        run --quiet ${codex} plugin add ${name}@${marketplaceName} \
          || warnEcho "codex plugin add ${name}@${marketplaceName} failed"
      '') (lib.attrNames plugins)}
    '';
  };
}
