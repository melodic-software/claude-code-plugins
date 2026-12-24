function names(a, b, kind,    i, t, n) {
  for (i = 1; i <= KN[a, kind]; i++) {
    t = K[a, kind, i]
    if (L[a, kind, t] <= L[b, kind, t]) continue
    if (++n > 5) { out = out "\n    ..."; break }
    out = out "\n    " t
  }
}
$1 == "rule" { if ($2 == "test-weaken-block") level = $3; next }
$2 == "unjudged" { unj = 1; next }
$2 == "expect" {
  if (!(($1, $3, $4) in P)) { N[$1]++; PA[$1, N[$1]] = $3; PE[$1, N[$1]] = $4 }
  P[$1, $3, $4]++
  next
}
$2 == "test" || $2 == "assertion" || $2 == "skip" {
  C[$1, $2] += $3
  if (!(($1, $2, $4) in L)) K[$1, $2, ++KN[$1, $2]] = $4
  L[$1, $2, $4] += $3
}
END {
  if (unj) exit
  sk = C[2, "skip"] - C[1, "skip"]
  rt = C[1, "test"] - C[2, "test"] - (sk > 0 ? sk : 0)
  ra = C[1, "assertion"] - C[2, "assertion"]
  if (rt > 0) { block = 1; out = out "\n- removed " rt " test block(s):"; names(1, 2, "test") }
  if (sk > 0) { block = 1; out = out "\n- added " sk " skip marker(s):"; names(2, 1, "skip") }
  if (ra > 0) { out = out "\n- removed " ra " assertion token(s):"; names(1, 2, "assertion") }
  for (i = 1; i <= N[1] && nc <= 5; i++) {
    a = PA[1, i]; e = PE[1, i]
    if (P[1, a, e] <= P[2, a, e]) continue
    for (j = 1; j <= N[2]; j++)
      if (PA[2, j] == a && PE[2, j] != e && P[2, a, PE[2, j]] > P[1, a, PE[2, j]]) {
        if (++nc > 5) { out = out "\n- ..."; break }
        out = out "\n- changed the expected value of " a " from " e " to " PE[2, j]
      }
  }
  if (out != "") printf "%s\t%s%s\n", block ? "block" : "advise", level, out
}
