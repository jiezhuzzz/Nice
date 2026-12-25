{ fetchzip }:
fetchzip rec {
  pname = "obsidian-git";
  version = "2.45.0";
  url = "https://github.com/Vinzent03/obsidian-git/releases/download/${version}/obsidian-git-${version}.zip";
  hash = "sha256-si8xeS4GddxDfnqNhxG1p65sNCYk/ApdUNL/tyTJiiU=";
  # Spares home-manager reading manifest.json out of the fetched plugin while
  # evaluating, which needs a builder for the host's platform.
  passthru.manifestId = "obsidian-git";
}
