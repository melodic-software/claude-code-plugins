# GENERATED from lib/docs-cache-sections.awk by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# https://spec.commonmark.org/0.31.2/#fenced-code-blocks
{
  cum[NR] = cum[NR - 1] + length($0) + 1
  line = $0; sub(/\r$/, "", line)
  match(line, /^ */)
  ind = RLENGTH
  rest = substr(line, ind + 1)
  ch = substr(rest, 1, 1)
  run = 0
  if (ind <= 3 && (ch == "`" || ch == "~")) { match(rest, ch == "`" ? "^`+" : "^~+"); run = RLENGTH }
  if (fence != "") {
    if (run >= flen && ch == fence && substr(rest, run + 1) ~ /^[ \t]*$/) fence = ""
    if (n) print > (d "/" n)
    next
  }
  if (run >= 3 && !(ch == "`" && index(substr(rest, run + 1), "`"))) {
    fence = ch; flen = run
  } else if (ind <= 3 && match(rest, /^#+/) && RLENGTH <= 6 && (length(rest) == RLENGTH || substr(rest, RLENGTH + 1, 1) ~ /[ \t]/)) {
    lvl = RLENGTH
    h = substr(rest, RLENGTH + 1)
    gsub(/\t/, " ", h); sub(/[ ]+#+[ ]*$/, "", h); sub(/^[ ]+/, "", h); sub(/[ ]+$/, "", h)
    for (i = n; i >= 1; i--) if (lv[i] >= lvl && !en[i]) en[i] = NR - 1
    if (n) close(d "/" n)
    n++; lv[n] = lvl; st[n] = NR
    path[lvl] = h
    for (i = lvl + 1; i <= 6; i++) path[i] = ""
    p = ""
    for (i = 1; i <= lvl; i++) if (path[i] != "") p = p (p == "" ? "" : " > ") path[i]
    hp[n] = p
    printf "" > (d "/" n)
    next
  }
  if (n) print > (d "/" n)
}
END {
  if (n) close(d "/" n)
  for (i = 1; i <= n; i++) {
    if (!en[i]) en[i] = NR
    printf "%d\t%d\t%d\t%d\t%d\t%s\n", i, lv[i], st[i], en[i], cum[en[i]] - cum[st[i] - 1] - (nonl && en[i] == NR), hp[i] > (d "/rows")
  }
}
