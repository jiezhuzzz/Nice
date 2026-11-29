{nice, ...}: {
  den.aspects.desktop.noctalia.bitwarden.homeManager = {pkgs, ...}: {
    programs.noctalia = {
      extraPackages = [pkgs.bitwarden-cli pkgs.wtype];

      settings = {
        plugins.enabled = ["noctalia/bitwarden"];

        plugin_settings."noctalia/bitwarden".server_url = "https://vault.${nice.facts.domain}";
      };
    };
  };
}
