let
  guardHooks =
    pkgs:
    let
      inherit (pkgs) lib;
      inherit (import ./_lib.nix { inherit pkgs; }) mkGuardHook commandGuardPreamble;

      guards = [
        (import ./_uv-only.nix)
        (import ./_nix-declarative.nix)
        (import ./_flake-lock.nix)
        (import ./_github-via-gh.nix { inherit lib; })
      ];

      # `deny` exits, so the first matching guard in `guards` wins.
      hookFor =
        matcher:
        let
          members = lib.filter (guard: guard.script ? ${matcher}) guards;
          name = "claude-${lib.toLower (lib.replaceStrings [ "|" ] [ "-" ] matcher)}-guard";
          keywords = lib.unique (lib.concatMap (guard: guard.keywords) members);
          text =
            lib.optionalString (matcher == "Bash") commandGuardPreamble
            + lib.concatMapStringsSep "\n" (guard: guard.script.${matcher}) members;
        in
        {
          inherit matcher;
          package = mkGuardHook name keywords text;
        };
    in
    {
      hooks = map hookFor (lib.unique (lib.concatMap (guard: lib.attrNames guard.script) guards));
      deny = lib.concatMap (guard: guard.deny) guards;
    };
in
{
  den.aspects.claude-code.hooks.homeManager =
    {
      lib,
      pkgs,
      ...
    }:
    let
      guards = guardHooks pkgs;
    in
    {
      programs.claude-code.settings = {
        hooks.PreToolUse = map (hook: {
          inherit (hook) matcher;
          hooks = [
            {
              type = "command";
              command = lib.getExe hook.package;
              timeout = 5;
            }
          ];
        }) guards.hooks;
        permissions.deny = guards.deny;
      };
    };

  perSystem =
    { pkgs, ... }:
    let
      inherit (pkgs) lib;
      guards = guardHooks pkgs;
      field = {
        Bash = "command";
        WebFetch = "url";
        Edit = "file_path";
        Write = "file_path";
      };
      hookFor =
        tool:
        lib.getExe
          (lib.findFirst (
            hook: lib.elem tool (lib.splitString "|" hook.matcher)
          ) (throw "no guard hook matches ${tool}") guards.hooks).package;
      cases = lib.flatten (
        lib.mapAttrsToList (
          expect:
          lib.mapAttrsToList (
            tool:
            map (
              case:
              let
                spec = if lib.isString case then { input = case; } else case;
              in
              builtins.toJSON {
                inherit expect;
                hook = hookFor tool;
                reason = spec.reason or "";
                input = {
                  tool_name = tool;
                  tool_input.${field.${tool}} = spec.input;
                };
              }
            )
          )
        ) (import ./_cases.nix)
      );
    in
    {
      checks.claude-code-guards =
        pkgs.runCommand "claude-code-guards-test" { nativeBuildInputs = [ pkgs.jq ]; }
          ''
            fail=0
            while IFS= read -r case; do
              hook=$(jq -r .hook <<<"$case")
              expect=$(jq -r .expect <<<"$case")
              want=$(jq -r .reason <<<"$case")
              input=$(jq -c .input <<<"$case")
              if ! decision=$("$hook" <<<"$input"); then
                echo "hook exited non-zero on $input"
                fail=1
                continue
              fi
              got=$(jq -r '.hookSpecificOutput.permissionDecision // "allow"' <<<"''${decision:-null}")
              reason=$(jq -r '.hookSpecificOutput.permissionDecisionReason // ""' <<<"''${decision:-null}")
              if [[ $got != "$expect" || $reason != *"$want"* ]]; then
                printf 'expected %s%s, got %s on %s\n' "$expect" "''${want:+ with \"$want\"}" "$got" "$input"
                fail=1
              fi
            done < ${pkgs.writeText "claude-code-guard-cases.jsonl" (lib.concatLines cases)}
            [[ $fail == 0 ]]
            touch "$out"
          '';
    };
}
