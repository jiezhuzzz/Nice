{ fetchzip }:
fetchzip rec {
  pname = "templater-obsidian";
  version = "2.27.0";
  url = "https://github.com/SilentVoid13/Templater/releases/download/${version}/templater-obsidian.zip";
  hash = "sha256-1TxocD8MCyWUHetUysAvxRjhB+poTYxFi5RhpyFSmE0=";
  stripRoot = false;
  # Spares home-manager reading manifest.json out of the fetched plugin while
  # evaluating, which needs a builder for the host's platform.
  passthru.manifestId = "templater-obsidian";
}
