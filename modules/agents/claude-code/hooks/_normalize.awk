delim != "" {
  line = $0
  sub(/^[ \t]+/, "", line)
  if (line == delim) delim = ""
  next
}

{
  opener = ""
  if (quote == "" && match($0, /(^|[^<])<<-?[ \t]*["']?[A-Za-z_][A-Za-z0-9_]*/)) {
    opener = substr($0, RSTART, RLENGTH)
    sub(/^.*<<-?[ \t]*["']?/, "", opener)
  }
  continued = 0
  n = length($0)
  for (i = 1; i <= n; i++) {
    c = substr($0, i, 1)
    if (c == "\\" && quote != "'") {
      if (i == n) {
        continued = 1
        break
      }
      c = substr($0, ++i, 1)
      printf "%s", (index(";&|()`", c) ? " " : "\\" c)
    } else if (quote != "") {
      if (c == quote) quote = ""
      else printf "%s", (index(";&|()`", c) ? " " : c)
    } else if (c == "\"" || c == "'") {
      quote = c
    } else {
      printf "%s", c
    }
  }
  printf "%s", (quote == "" && !continued ? "\n" : " ")
  if (opener != "") delim = opener
}
