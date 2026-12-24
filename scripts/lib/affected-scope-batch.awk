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

{
  for (i = 1; i <= n; i++) {
    if (!(i in matched) && $0 ~ re[i]) {
      matched[i] = 1
      print s[i] "\t" g[i]
    }
  }
}
