{ fetchzip }:
fetchzip rec {
  pname = "obsidian-iconic";
  version = "1.1.11";
  url = "https://github.com/gfxholo/iconic/releases/download/${version}/iconic-${version}.zip";
  hash = "sha256-uhqjtIEfM7vvoGhHJA3APzMC9Er0tSznlN5gyVYLZ7w=";
  # Spares home-manager reading manifest.json out of the fetched plugin while
  # evaluating, which needs a builder for the host's platform.
  passthru.manifestId = "iconic";
}
