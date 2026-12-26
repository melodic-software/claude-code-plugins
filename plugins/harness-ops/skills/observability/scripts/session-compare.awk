function width(s, w) { return length(s) > w ? length(s) : w }
$1 == "temporality" { bad = bad sprintf("  %s, session %s: aggregationTemporality %s\n", $2, $3, $4) }
$1 == "tokens" {
  nt++; tok[nt] = $0
  sw = width($2, sw); mw = width($3, mw); ew = width($4, ew)
  for (i = 5; i <= 8; i++) total[$2, i] += $i
}
$1 == "cost" {
  nc++; cost[nc] = $0
  if ($3 == 0) missing = missing " " $2
  status[$8] = 1
}
END {
  if (bad != "") {
    printf "session-compare: cannot reconcile: cumulative metrics. Summing data points is valid for delta temporality only; the exporter sends\n%sSet OTEL_EXPORTER_OTLP_METRICS_TEMPORALITY_PREFERENCE=delta (the documented default).\n", bad > "/dev/stderr"
    exit 2
  }
  if (missing != "") {
    printf "session-compare: no token or cost metric rows for session(s)%s in the hot store at %s. The session may have aged to the cold tier, or ran with OTEL_METRICS_INCLUDE_SESSION_ID off.\n", missing, ENVIRON["STORE"] > "/dev/stderr"
    exit 2
  }
  sw = width(a, width(b, width("session", sw))); mw = width("(all)", width("model", mw)); ew = width("(all)", width("effort", ew))
  printf "Same-task comparison: %s vs %s (hot store %s)\n", a, b, ENVIRON["STORE"]
  print context
  print "Costs are the estimate Claude Code reports; on a subscription they measure work, not a bill.\n"
  fmt = "%-" sw "s  %-" mw "s  %-" ew "s  %10s  %10s  %12s  %13s\n"
  print "Tokens by type (claude_code.token.usage); effort unset = the request carried no effort level"
  printf fmt, "session", "model", "effort", "input", "output", "cacheRead", "cacheCreation"
  for (r = 1; r <= nt; r++) { split(tok[r], f, "\t"); printf fmt, f[2], f[3], f[4], f[5], f[6], f[7], f[8] }
  for (k = 1; k <= 2; k++) {
    s = (k == 1) ? a : b
    printf fmt, s, "(all)", "(all)", total[s, 5] + 0, total[s, 6] + 0, total[s, 7] + 0, total[s, 8] + 0
  }
  cfmt = "%-" sw "s  %10s  %10s  %10s  %12s  %s\n"
  print "\nCost reconciliation (claude_code.cost.usage, the total of record, vs api_request events)"
  printf cfmt, "session", "metric_usd", "events_usd", "gap_usd", "api_requests", "status"
  for (r = 1; r <= nc; r++) {
    split(cost[r], f, "\t")
    printf cfmt, f[2], sprintf("%.6f", f[4]), sprintf("%.6f", f[5]), sprintf("%.6f", (f[8] == "match") ? 0 : f[6]), f[7], f[8]
  }
  if ("events short" in status)
    print "events short: before Claude Code 2.1.349, api_request events could be missing for text responses, cancelled/failed turns, and background requests (closed anthropics/claude-code#98193); on 2.1.349+, check for dropped log exports; compare costs on metric_usd."
  if ("events exceed metric" in status)
    print "events exceed metric: unexplained; look for a duplicate export or two Collectors writing one store."
}
