{ lib }:
let
  hosts = [
    "github.com"
    "www.github.com"
    "api.github.com"
    "gist.github.com"
    "codeload.github.com"
    "raw.githubusercontent.com"
    "gist.githubusercontent.com"
    "objects.githubusercontent.com"
  ];

  scope = "Only ${lib.concatStringsSep ", " (lib.init hosts)} and ${lib.last hosts} are covered: docs.github.com, github.blog and *.github.io are ordinary pages and stay fetchable.";

  mapper = ''
    github_cli_host() {
      case $1 in
        ${lib.concatStringsSep " | " hosts}) return 0 ;;
        *) return 1 ;;
      esac
    }

    url_host() {
      local h=''${1#*://}
      h=''${h%%/*}
      h=''${h%%[?#;)&|]*}
      h=''${h#*@}
      h=''${h%%:*}
      printf '%s' "''${h,,}"
    }

    gh_for_url() {
      local host path slug kind id ref start
      local -a seg
      host=$(url_host "$1")
      path=''${1#*://}
      case $path in
        */*) path=''${path#*/} ;;
        *) path="" ;;
      esac
      path=''${path%%[?#;)&|]*}
      path=''${path%/}
      IFS=/ read -r -a seg <<<"$path"
      slug=''${seg[0]-}/''${seg[1]-}
      kind=''${seg[2]-}
      id=''${seg[3]-}

      case $host in
        api.github.com)
          printf 'gh api %s' "$path"
          return
          ;;
        gist.github.com | gist.githubusercontent.com)
          printf 'gh gist view %s' "''${seg[1]-''${seg[0]-}}"
          return
          ;;
        raw.githubusercontent.com)
          ref=$kind
          start=3
          if [[ $kind == refs ]]; then
            ref=''${seg[4]-}
            start=5
          fi
          printf "gh api -H 'Accept: application/vnd.github.raw' 'repos/%s/contents/%s?ref=%s'" \
            "$slug" "$(IFS=/; printf '%s' "''${seg[*]:start}")" "$ref"
          return
          ;;
        objects.githubusercontent.com)
          printf 'gh release download <tag> --repo <owner>/<repo> --pattern <asset>'
          return
          ;;
        codeload.github.com)
          printf 'gh repo clone %s, or gh release download --repo %s' "$slug" "$slug"
          return
          ;;
      esac

      case $kind in
        issues)
          if [[ -n $id ]]; then
            printf 'gh issue view %s --repo %s --comments' "$id" "$slug"
          else
            printf 'gh issue list --repo %s' "$slug"
          fi
          ;;
        pull | pulls)
          if [[ -n $id ]]; then
            printf 'gh pr view %s --repo %s --comments (diff: gh pr diff %s --repo %s)' "$id" "$slug" "$id" "$slug"
          else
            printf 'gh pr list --repo %s' "$slug"
          fi
          ;;
        blob | raw)
          printf "gh api -H 'Accept: application/vnd.github.raw' 'repos/%s/contents/%s?ref=%s'" \
            "$slug" "$(IFS=/; printf '%s' "''${seg[*]:4}")" "$id"
          ;;
        tree)
          printf "gh api 'repos/%s/contents/%s?ref=%s'" \
            "$slug" "$(IFS=/; printf '%s' "''${seg[*]:4}")" "$id"
          ;;
        releases)
          case $id in
            download) printf 'gh release download %s --repo %s --pattern %s' "''${seg[4]-}" "$slug" "''${seg[5]-}" ;;
            tag) printf 'gh release view %s --repo %s' "''${seg[4]-}" "$slug" ;;
            latest) printf 'gh release view --repo %s' "$slug" ;;
            ''') printf 'gh release list --repo %s' "$slug" ;;
            *) printf 'gh release view %s --repo %s' "$id" "$slug" ;;
          esac
          ;;
        commit | commits)
          printf 'gh api repos/%s/commits/%s' "$slug" "$id"
          ;;
        compare)
          printf 'gh api repos/%s/compare/%s' "$slug" "$id"
          ;;
        actions)
          if [[ $id == runs && -n ''${seg[4]-} ]]; then
            printf 'gh run view %s --repo %s --log' "''${seg[4]-}" "$slug"
          else
            printf 'gh run list --repo %s' "$slug"
          fi
          ;;
        ''')
          if [[ -n ''${seg[1]-} ]]; then
            printf 'gh repo view %s' "$slug"
          elif [[ -n ''${seg[0]-} ]]; then
            printf 'gh repo list %s' "''${seg[0]-}"
          else
            printf 'gh api <endpoint>'
          fi
          ;;
        *)
          printf 'gh repo view %s, or gh api repos/%s/<endpoint>' "$slug" "$slug"
          ;;
      esac
    }

  '';
in
{
  keywords = [ "github" ];
  deny =
    map (host: "WebFetch(domain:${host})") hosts
    ++
      lib.concatMap
        (
          tool:
          map (pattern: "Bash(${tool} ${pattern})") (
            [ "*://github.com*" ] ++ map (host: "*${host}*") (lib.remove "github.com" hosts)
          )
        )
        [
          "curl"
          "wget"
        ];
  script = {
    Bash = mapper + ''
      while IFS= read -r segment; do
        read -ra toks <<<"$segment"
        i=0
        while [[ ''${toks[i]-} =~ ^[A-Za-z_][A-Za-z0-9_]*= || ''${toks[i]-} == env ]]; do
          i=$((i + 1))
        done
        program=''${toks[i]-}
        case ''${program##*/} in
          curl | wget | xh | aria2c | http | https | httpie | w3m | lynx) ;;
          *) continue ;;
        esac
        for tok in "''${toks[@]:i+1}"; do
          if [[ $tok == "#"* ]]; then
            break
          fi
          [[ ''${tok,,} == *github* ]] || continue
          if github_cli_host "$(url_host "$tok")"; then
            deny "Fetching GitHub with curl/wget is not how this machine reads it: the request is unauthenticated, so private repos 404 and the anonymous rate limit applies, and an HTML page buries the record you actually want. The gh CLI is installed and already logged in. Use this instead: $(gh_for_url "$tok") — 'gh api <endpoint>' reaches anything else in the REST API (--paginate for lists, --jq to filter), and 'gh release download' / 'gh repo clone' pull files down. ${scope} git over https is untouched, so 'git clone https://github.com/...' is fine. Do not work around this with a different downloader."
          fi
        done
      done <<<"''${cmd//[;&|()\`]/$'\n'}"
    '';

    WebFetch = mapper + ''
      url=$(jq -r '.tool_input.url // ""' <<<"$input")
      if github_cli_host "$(url_host "$url")"; then
        deny "GitHub is read through the gh CLI here, never fetched as a web page: the fetch is unauthenticated, so private repos 404 and the anonymous rate limit applies, and the HTML hands back the furniture around the record instead of the record — a PR without its diff or review threads, a file inside a viewer, a run without its logs. Use this instead: $(gh_for_url "$url") — 'gh api <endpoint>' reaches anything else in the REST API (--paginate for lists, --jq to filter). ${scope}"
      fi
    '';
  };
}
