NR == 1 { header("id reference_label judge_verdict stratum" (ho ? " split" : "")); next }
ho && $col["split"] != "holdout" { next }
{
  s = $col["stratum"]
  if (!(s in seen)) { seen[s] = 1; order[++ns] = s }
  add(s); add("all")
}
function add(g,   h, j, r) {
  n[g]++
  h = $col["reference_label"]; j = $col["judge_verdict"]
  for (r = 1; r <= nr; r++) { pair(g, "user-" rater(r), h, $col[R[r]]); if ($col[R[r]] != "") rated[r] = 1 }
  pair(g, "judge-user", h, j)
  if (j != "" && h != "") cm[g, j, h]++
  if (h != "") { nh[g]++; if (h == "FLAG") pf[g]++ }
  if (h == "UNKNOWN") { hu[g]++; if (j == "UNKNOWN") ok[g]++; if (j == "FLAG" || j == "PASS") over[g]++ }
  if (h == "FLAG" && (j == "FLAG" || j == "PASS")) rd[g]++
}
function rater(r,   x) { x = R[r]; sub(/_label$/, "", x); return x }
function pair(g, k, u, x) {
  if (u == "" || x == "") return
  if (u != "UNKNOWN") { cd[g, k]++; if (x == "UNKNOWN") return; cv[g, k]++ }
  cnt[g, k]++; if (u == x) po[g, k]++
  pu[g, k, u]++; px[g, k, x]++
}
function kappa(g, k,   t, e, i, o) {
  t = cnt[g, k]
  if (!t) return "NA"
  o = po[g, k] / t; e = 0
  for (i = 1; i <= 3; i++) e += pu[g, k, L[i]] * px[g, k, L[i]]
  e /= t * t
  if (e >= 1) return "NA"
  return sprintf("%.4f", (o - e) / (1 - e))
}
function kline(g, k,   v) {
  v = kappa(g, k)
  printf "kappa %s in %s %s (n=%d) coverage %s agreement %s", k, g, v, cnt[g, k], share(cv[g, k], cd[g, k]), share(po[g, k], cnt[g, k])
  if (g == "all" && k != "judge-user" && v != "NA" && v + 0 < 0.6) printf " failed"
  printf "\n"
}
function show(g,   r, i, j, tp, jf) {
  print "stratum " g " n=" n[g]
  for (r = 1; r <= nr; r++) if (rated[r]) kline(g, "user-" rater(r))
  kline(g, "judge-user")
  for (i = 1; i <= 3; i++) {
    printf "confusion %s judge=%s", g, L[i]
    for (j = 1; j <= 3; j++) printf " %s=%d", L[j], cm[g, L[i], L[j]]
    printf "\n"
  }
  tp = cm[g, "FLAG", "FLAG"]; jf = 0
  for (j = 1; j <= 3; j++) jf += cm[g, "FLAG", L[j]]
  print "flag-precision " g " " wilson(tp, jf)
  print "flag-recall " g " " wilson(tp, rd[g])
  print "prevalence " g " " share(pf[g], nh[g])
  printf "flag-n %s %d\n", g, pf[g]
  print "unknown " g " user=" hu[g] + 0 " correct=" ok[g] + 0 " over-reach=" over[g] + 0
}
END { if (BAD) exit BAD; for (i = 1; i <= ns; i++) show(order[i]); show("all") }
