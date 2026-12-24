function load_budgets(  n, i, pairs, kv) {
  n = split(budgets, pairs, ",")
  for (i = 1; i <= n; i++) if (split(pairs[i], kv, "=") == 2) budget[kv[1]] = kv[2]
}
function flag_reason(budget_ms,  reason, sn, z, floor_ms) {
  if (budget_ms != "" && $8 + 0 > budget_ms + 0) reason = "p95>budget"
  sn = $9 + 0
  if (sn >= min_sessions && $10 != "") {
    z = ($11 + 0 - sn / 2) / sqrt(sn / 4)
    floor_ms = 0.5 * $7; if (floor_ms < 100) floor_ms = 100
    if (z >= 1.645 && $10 + 0 >= floor_ms) reason = reason (reason ? "," : "") "slope"
  }
  return reason ""
}
