function to_regex(g,    i, ch, out) {
  out = "^"
  for (i = 1; i <= length(g); i++) {
    ch = substr(g, i, 1)
    if (ch == "*") out = out ".*"
    else if (ch == "?") out = out "."
    else if (ch ~ /[.+^${}()|\\[\]]/) out = out "\\" ch
    else out = out ch
  }
  return out "$"
}

FNR == NR {
  n++
  s[n] = $1
  g[n] = $2
  re[n] = to_regex($2)
  next
}

{ path[++m] = $0 }

END {
  for (i = 1; i <= n; i++) {
    for (p = 1; p <= m; p++) {
      if (path[p] ~ re[i]) {
        hits[p] = hits[p] s[i] "\t" g[i] "\n"
        break
      }
    }
  }
  for (p = 1; p <= m; p++) printf "%s", hits[p]
}
