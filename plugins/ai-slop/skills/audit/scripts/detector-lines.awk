/^Finding: rule=ai-slop\/audit\/rule-em-dash file=/ {
  s = $0
  sub(/^Finding: rule=ai-slop\/audit\/rule-em-dash file=/, "", s)
  if (match(s, / line=[0-9]+ fired=/)) {
    n = substr(s, RSTART + 6, RLENGTH - 13) + 0
    s = substr(s, 1, RSTART - 1)
    if (!((s, n) in seen)) { seen[s, n] = 1; m[s]++; v[s, m[s]] = n }
  }
  c[s]++
}
/^Declined: file=/ {
  s = $0
  sub(/^Declined: file=/, "", s)
  sub(/ cause=[^ ]*$/, "", s)
  print "D\t-\t" s
}
END {
  for (k in c) {
    for (i = 2; i <= m[k]; i++) {
      x = v[k, i]
      for (j = i - 1; j >= 1 && v[k, j] > x; j--) v[k, j + 1] = v[k, j]
      v[k, j + 1] = x
    }
    out = ""
    for (i = 1; i <= m[k]; i++) out = out "," v[k, i]
    printf "%d\t%s\t%s\n", c[k], (out == "" ? "-" : substr(out, 2)), k
  }
}
