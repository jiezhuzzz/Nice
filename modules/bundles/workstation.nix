{ den, ... }: {
  den.aspects.workstation.includes = with den.aspects; [
    core
    fish
    zed
    obsidian
    rime
    ghostty
    ssh-identities
    ssh-agent-keys
    uchicago-vpn
    git-signing
    agenix-cli
  ];
}
