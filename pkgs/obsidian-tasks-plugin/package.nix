{fetchzip}:
fetchzip rec {
  pname = "obsidian-tasks-plugin";
  version = "8.7.0";
  url = "https://github.com/obsidian-tasks-group/obsidian-tasks/releases/download/${version}/obsidian-tasks-${version}.zip";
  hash = "sha256-0Vss92LjDMeMTgmxEUi12JSE0kBA0pjkqaFWN6xXSWc=";
  # Spares home-manager reading manifest.json out of the fetched plugin while
  # evaluating, which needs a builder for the host's platform.
  passthru.manifestId = "obsidian-tasks-plugin";
}
