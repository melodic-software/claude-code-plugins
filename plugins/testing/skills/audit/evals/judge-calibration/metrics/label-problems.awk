BEGIN { ok["FLAG"] = ok["PASS"] = ok["UNKNOWN"] = 1 }
NR == 1 { header("id reference_label stratum split"); next }
{
  id[NR] = $col["id"]; h[NR] = $col["reference_label"]; st[NR] = $col["stratum"]; sp[NR] = $col["split"]
  for (r = 1; r <= nr; r++) { v[NR, r] = $col[R[r]]; if (v[NR, r] != "") conf[r] = 1 }
  n[st[NR]]++; if (sp[NR] == "holdout") ho[st[NR]]++
}
END {
  if (BAD) exit BAD
  for (i = 2; i <= NR; i++) {
    if (!(h[i] in ok)) print id[i] ": reference_label \"" h[i] "\" is not FLAG, PASS or UNKNOWN"
    for (r = 1; r <= nr; r++) if (conf[r] && !(v[i, r] in ok)) print id[i] ": " R[r] " \"" v[i, r] "\" is not FLAG, PASS or UNKNOWN"
    if (st[i] == "") print id[i] ": stratum is empty"
    if (sp[i] != "tune" && sp[i] != "holdout") print id[i] ": split \"" sp[i] "\" is not tune or holdout"
  }
  for (s in n) if (3 * ho[s] < n[s]) print s ": holdout " ho[s] + 0 " of " n[s] " is under a third"
}
