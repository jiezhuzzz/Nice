{
  fetchurl,
  lib,
  linkFarm,
}:
let
  version = "9.1.4";
  hashes = {
    "manifest.json" = "sha256-Z6T/joSGB2RKMJK7WwFsk026BnKjQRFD4xQ0isbU9+c=";
    "theme.css" = "sha256-tj74oWJSmgapRbUaTaz3MzOx0nNmC+Jsht70VVhJlqg=";
  };
in
(linkFarm "obsidian-minimal-${version}" (
  lib.mapAttrs (
    name: hash:
    fetchurl {
      url = "https://github.com/kepano/obsidian-minimal/releases/download/${version}/${name}";
      inherit hash;
    }
  ) hashes
)).overrideAttrs
  (prev: {
    inherit version;
    # Spares home-manager reading manifest.json out of the fetched theme while
    # evaluating, which needs a builder for the host's platform.
    passthru = prev.passthru // {
      manifestId = "Minimal";
    };
  })
