{
  deny = {
    Bash = [
      "python x.py"
      {
        input = "cd /tmp && python3 foo.py";
        reason = "Use this instead: cd /tmp && uv run foo.py";
      }
      "cd /tmp\npython3 foo.py"
      "`python3 foo.py`"
      {
        input = "FOO=1 python3 foo.py";
        reason = "Use this instead: FOO=1 uv run foo.py";
      }
      "env python3 foo.py"
      {
        input = "/usr/bin/python3 foo.py";
        reason = "Use this instead: uv run foo.py";
      }
      "python3.12 foo.py"
      {
        input = "echo 1 | python3 -c 'print(1)'";
        reason = "Use this instead: echo 1 | uv run python -c";
      }
      "pip install x"
      "pip3 install x"
      "uv pip install x"
      {
        input = "python -m pip install requests";
        reason = "Installing with pip";
      }
      "nix-env -iA nixpkgs.x"
      "nix-env -f '<nixpkgs>' -i hello"
      "nix profile install nixpkgs#hello"
      "curl https://github.com/o/r"
      "curl \"https://github.com/o/r\""
      "curl -s https://GitHub.com/o/r/blob/main/README.md"
      "cd /tmp\ncurl -sL https://github.com/o/r/archive/main.tar.gz"
      "curl -sL \\\n  https://github.com/o/r"
      "FOO=1 curl https://github.com/o/r"
      "/usr/bin/curl https://github.com/o/r"
      "echo $(curl -s https://api.github.com/repos/o/r)"
      {
        input = "curl https://github.com/o/r/issues/5; echo done";
        reason = "Use this instead: gh issue view 5 --repo o/r --comments";
      }
      "wget raw.githubusercontent.com/o/r/main/x"
      {
        input = "curl -sL https://raw.githubusercontent.com/o/r/main/a/b.md";
        reason = "'repos/o/r/contents/a/b.md?ref=main'";
      }
    ];
    WebFetch = [
      "https://github.com/o/r"
      "https://GitHub.com/o/r"
      {
        input = "https://github.com/o/r/issues/5)";
        reason = "Use this instead: gh issue view 5 --repo o/r --comments";
      }
      "https://raw.githubusercontent.com/o/r/main/f"
    ];
    Edit = [
      "/x/flake.lock"
      "flake.lock"
    ];
    Write = [ "/x/flake.lock" ];
  };

  allow = {
    Bash = [
      "uv run python -c 'print(1)'"
      "uv run script.py"
      "pipx install foo"
      "git commit -m \"drop py2; python 3.12 only\""
      "grep -rn \"uv pip\\|pip install\" ."
      "nix-env -q | grep -i foo"
      "nix-env --list-generations && grep -i x y"
      "curl -s https://example.com/x && git clone https://github.com/o/r"
      "wget https://example.com/a.tgz # mirror of github.com"
      "curl -s https://docs.github.com/en/rest"
      "git clone https://github.com/o/r"
      "gh api repos/o/r"
      "cat > run.sh <<'EOF'\npython3 app.py\nEOF"
      "cat > run.sh <<-EOF\n\tpip install x\n\tEOF\necho done"
    ];
    WebFetch = [
      "https://docs.github.com/x"
      "https://github.blog/x"
      "https://o.github.io/r"
    ];
    Edit = [
      "/x/flake.lock.bak"
      "/x/flake.nix"
    ];
  };
}
