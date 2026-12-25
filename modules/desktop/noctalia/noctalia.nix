{ den, ... }: {
  den.aspects.desktop.noctalia = {
    includes = [ den.aspects.desktop.noctalia._ ];

    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        inherit (config.nice.noctalia) extraPackages;
      in
      {
        options.nice.noctalia.extraPackages = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
        };

        config.programs.noctalia.package = pkgs.symlinkJoin {
          name = "${pkgs.noctalia.name}-wrapped";
          paths = [ pkgs.noctalia ];
          nativeBuildInputs = [ pkgs.makeWrapper ];
          postBuild = ''
            wrapProgram $out/bin/noctalia --prefix PATH : ${lib.makeBinPath extraPackages}
          '';
          inherit (pkgs.noctalia) meta;
        };
      };
  };
}
