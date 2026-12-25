{
  fetchurl,
  lib,
  linkFarm,
}:
let
  version = "9.0.0";
  hashes = {
    "main.js" = "sha256-91TgzmUj5DO/+OeZWoSPfX+sIFOZ+as7ElhDAmH9kMQ=";
    "manifest.json" = "sha256-IDj5wfXKAm68Hz4Va62XxnHSxAGiBxg4RQjvcgcejF8=";
    "styles.css" = "sha256-UAhHYNqSelv1rBudO5YNxS4dCjv2kOVN+PTXb4ISYow=";
  };
in
(linkFarm "obsidian-minimal-settings-${version}" (
  lib.mapAttrs (
    name: hash:
    fetchurl {
      url = "https://github.com/kepano/obsidian-minimal-settings/releases/download/${version}/${name}";
      inherit hash;
    }
  ) hashes
)).overrideAttrs
  (prev: {
    inherit version;
    # Spares home-manager reading manifest.json out of the fetched plugin while
    # evaluating, which needs a builder for the host's platform.
    passthru = prev.passthru // {
      manifestId = "obsidian-minimal-settings";
    };
  })
