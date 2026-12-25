{
  keywords = [
    "pip"
    "python"
  ];
  deny = [
    "Bash(python *)"
    "Bash(python3 *)"
    "Bash(pip *)"
    "Bash(pip3 *)"
    "Bash(uv pip *)"
  ];
  script.Bash = ''
    python='python(3(\.[0-9]+)?)?'
    if [[ "$cmd" =~ $sep(uv[[:space:]]+pip|pip(3(\.[0-9]+)?)?|''${python}[[:space:]]+-m[[:space:]]*pip)([[:space:]]|$) ]]; then
      deny "Installing with pip is not how this machine does Python. For a standalone script, declare dependencies inline with PEP 723 script metadata and run it with 'uv run script.py' — 'uv add --script script.py <pkg>' edits that block for you. Inside a project, use 'uv add <pkg>'. Do not fall back to writing the task in shell instead; uv is installed and is the supported path."
    fi

    if [[ "$cmd" =~ $sep$python([[:space:]]|$) ]]; then
      runner="uv run"
      if [[ "$cmd" =~ $sep''${python}[[:space:]]+- ]]; then
        runner="uv run python"
      fi
      suggestion=$(sed -E "s@((^|[;&|(\`])[[:space:]]*([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*(env[[:space:]]+)?)([^[:space:];&|()\`]*/)?''${python}[[:space:]]@\1$runner @g" <<<"$raw")
      deny "Run Python through uv, never a bare interpreter. Use this instead: $suggestion — if it needs third-party packages, declare them inline with PEP 723 first ('uv add --script <script> <pkg>'). Do not work around this by rewriting the task in shell, awk or a heredoc; uv is installed and is the supported path."
    fi
  '';
}
