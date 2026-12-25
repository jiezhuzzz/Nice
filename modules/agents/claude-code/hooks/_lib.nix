{ pkgs }:
let
  inherit (pkgs) lib;
in
{
  # Verified against claude-code 2.1.222: a PreToolUse hook is consulted before
  # the permission rules, so its reason is what the model sees; each guard's
  # `deny` list is only a backstop for a hook that errors and fails open.
  #
  # Deny rather than rewrite via updatedInput: a rewrite leaves the agent
  # reading output from a command it did not write.
  #
  # `keywords` must be a lowercase superset of what the checks in `text` can
  # match.
  mkGuardHook =
    name: keywords: text:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [
        pkgs.jq
        pkgs.gnused
        pkgs.gawk
      ];
      text = ''
        input=$(cat)

        case "''${input,,}" in
          ${lib.concatMapStringsSep " | " (k: "*${lib.escapeShellArg (lib.toLower k)}*") keywords}) ;;
          *) exit 0 ;;
        esac

        deny() {
          jq -nc --arg reason "$1" \
            '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$reason}}'
          exit 0
        }
      ''
      + text;
    };

  # Guards match `cmd`, which has no heredoc bodies and no separators inside
  # quotes, so a commit message or grep pattern naming `python` is not read as
  # a command. `sep` anchors to command position so a guard does not match its
  # own advice, such as `uv run python -c ...`.
  #
  # LC_ALL=C: in a UTF-8 locale gawk's substr indexes from the start of the
  # line, which makes the normalizer's per-character loop quadratic.
  commandGuardPreamble = ''
    raw=$(jq -r '.tool_input.command // ""' <<<"$input")
    cmd=$(LC_ALL=C gawk -f ${./_normalize.awk} <<<"$raw")
    sep=$'(^|[;&|(\n`])[[:space:]]*([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*(env[[:space:]]+)?([^[:space:];&|()`]*/)?'
    same=$'[^;&|()\n`]*'
  '';
}
