FNR == 1 && NR == 1 { header("id reference_label" (ho ? " split" : "")); next }
NR == FNR {
  known[$col["id"]] = 1
  if ((!ho || $col["split"] == "holdout") && $col["reference_label"] != "") { h[$col["id"]] = $col["reference_label"]; ids[++nl] = $col["id"] }
  next
}
FNR == 1 { a = FILENAME; sub(/^.*\//, "", a); runs = sub(/\.runs\.tsv$/, "", a); sub(/\.tsv$/, "", a); if (!runs) arms[++na] = a }
runs { cost[a] += $1; w[a, ++nw[a]] = $2; tw[a] += $2; next }
{
  if (!($1 in known)) bad[a] = bad[a] " unknown " $1
  else if ((a, $1) in v) bad[a] = bad[a] " duplicate " $1
  v[a, $1] = $2
  judged[a]++
}
function mcnemar(x, y,   i, b, c, n, m, k, t, s) {
  for (i = 1; i <= nl; i++) {
    if (ok[x, ids[i]] && !ok[y, ids[i]]) b++
    if (!ok[x, ids[i]] && ok[y, ids[i]]) c++
  }
  n = b + c; m = b < c ? b : c
  if (!n) return 1
  t = 1; for (k = 1; k <= n; k++) t /= 2
  for (k = 0; k <= m; k++) { s += t; t = t * (n - k) / (k + 1) }
  return 2 * s > 1 ? 1 : 2 * s
}
function better(x, y, acc) {
  if (y == "") return 1
  if (acc && right[x] != right[y]) return right[x] > right[y]
  if ((cls[x] == "sonnet") != (cls[y] == "sonnet")) return cls[x] == "sonnet"
  if (p95[x] != p95[y]) return p95[x] < p95[y]
  return cpr[x] < cpr[y]
}
function pick(c,   i, top, best) {
  for (i = 1; i <= na; i++) if ((c == "" || cls[arms[i]] == c) && better(arms[i], top, 1)) top = arms[i]
  for (i = 1; i <= na; i++) if ((c == "" || cls[arms[i]] == c) && mcnemar(arms[i], top) >= 0.05 && better(arms[i], best, 0)) best = arms[i]
  return best
}
END {
  if (BAD) exit BAD
  for (i = 1; i <= na; i++) {
    a = arms[i]
    for (x in known) if (!((a, x) in v)) bad[a] = bad[a] " missing " x
    if (bad[a] != "") { print "metrics.sh: sweep/" a ".tsv:" bad[a] > "/dev/stderr"; BAD = 2 }
  }
  if (BAD) exit BAD
  for (i = 1; i <= na; i++) {
    a = arms[i]; cls[a] = a; sub(/-.*/, "", cls[a]); eff[a] = a; sub(/^[^-]*-/, "", eff[a])
    for (j = 1; j <= nl; j++) {
      id = ids[j]; x = v[a, id]; y = h[id]
      ok[a, id] = x == y; right[a] += x == y
      if (x == "FLAG") { jf[a]++; if (y == "FLAG") tp[a]++ }
      if (y == "FLAG" && (x == "FLAG" || x == "PASS")) rd[a]++
      if (y == "FLAG" || y == "PASS") { cd[a]++; if (x == "FLAG" || x == "PASS") cv[a]++ }
    }
    n = nw[a]
    for (j = 2; j <= n; j++) { t = w[a, j]; for (k = j - 1; k >= 1 && w[a, k] + 0 > t + 0; k--) w[a, k + 1] = w[a, k]; w[a, k + 1] = t }
    med[a] = !n ? 0 : n % 2 ? w[a, (n + 1) / 2] : (w[a, n / 2] + w[a, n / 2 + 1]) / 2
    p95[a] = n ? w[a, int((95 * n + 99) / 100)] : 0
    cpr[a] = judged[a] ? cost[a] / judged[a] : 0
  }
  top = ""
  for (i = 1; i <= na; i++) if (better(arms[i], top, 1)) top = arms[i]
  for (i = 1; i <= na; i++) {
    a = arms[i]
    printf "| %s | %s | %s | %s | %s | %s | $%.4f | %.1f s | %.1f s | %.1f s | %.4f |\n", cls[a], eff[a], share(right[a], nl),
      wilson(tp[a], jf[a]), wilson(tp[a], rd[a]), share(cv[a], cd[a]), cpr[a], med[a], p95[a], tw[a], mcnemar(a, top)
  }
  if (!na) { print "chosen: none (no sweep files)"; exit }
  c = pick(""); print ""; print "chosen: " cls[c] " " eff[c]
  f = pick(cls[c] == "sonnet" ? "opus" : "sonnet")
  print "fallback: " (f == "" ? "none" : cls[f] " " eff[f])
}
