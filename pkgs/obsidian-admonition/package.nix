{ fetchzip }:
fetchzip rec {
  pname = "obsidian-admonition";
  version = "12.0.11";
  url = "https://github.com/ebullient/obsidian-admonition/releases/download/${version}/obsidian-admonition-${version}.zip";
  hash = "sha256-m3Ckb4NzvmF9+Ex5opbzNiiItTSHRj/kq4ZxlAxUIUM=";
  # Spares home-manager reading manifest.json out of the fetched plugin while
  # evaluating, which needs a builder for the host's platform.
  passthru.manifestId = "obsidian-admonition";
}
