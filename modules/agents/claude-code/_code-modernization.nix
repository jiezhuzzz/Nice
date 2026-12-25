# Upstream runs its helper scripts with a bare `python3`, which this machine
# only allows through uv (see hooks/_uv-only.nix).
{
  runCommand,
  src,
}:
runCommand "code-modernization" { } ''
  cp -r ${src} $out
  chmod -R u+w $out
  cd $out

  header='#!/usr/bin/env -S uv run --script
  # /// script
  # requires-python = ">=3.8"
  # dependencies = []
  # ///'

  for script in scripts/*.py; do
    substituteInPlace "$script" --replace-fail '#!/usr/bin/env python3' "$header"
  done

  printf '%s\n' "$header" > scripts/render_topology.py
  awk '
    /^python3 - .*topology-viewer\.html/ {
      sub(/^python3 - /, "uv run \"''${CLAUDE_PLUGIN_ROOT}/scripts/render_topology.py\" ")
      sub(/ <<.EOF.$/, "")
      print
      body = 1
      next
    }
    body && /^EOF$/ { body = 0; next }
    body { print >> "scripts/render_topology.py"; next }
    { print }
  ' commands/modernize-map.md > "$TMPDIR/modernize-map.md"
  mv "$TMPDIR/modernize-map.md" commands/modernize-map.md
  grep -q TOPOLOGY_DATA scripts/render_topology.py

  sed -i -z -E \
    -e 's#python3([[:space:]]+"\$\{CLAUDE_PLUGIN_ROOT\}/scripts/)#uv run\1#g' \
    -e 's#`python3`([[:space:]]+is[[:space:]]+missing)#`uv`\1#g' \
    commands/*.md

  substituteInPlace commands/modernize-preflight.md --replace-fail \
    '`python3` (3.8 or newer; on Windows it may be `python` or `py -3`: use whichever runs Python 3 wherever a command says `python3`)' \
    '`uv` (runs the PEP 723 scripts and finds or fetches Python 3.8 or newer itself)'

  if grep -rlzE 'python3[[:space:]]+(-[[:space:]]|"?\$\{CLAUDE_PLUGIN_ROOT\})' commands agents workflows; then
    echo "code-modernization still runs python3 directly in the files above" >&2
    exit 1
  fi
''
