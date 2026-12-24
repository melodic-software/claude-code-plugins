function width(s, w) { return length(s) > w ? length(s) : w }
$1 == "temporality" { bad = bad sprintf("  %s: aggregationTemporality %s\n", $2, $3) }
$1 == "item" {
  iw = width(it, iw)
  if ($3 != "") { nc++; cw = width($3, cw) }
}
$1 == "ambiguous" { amb = amb " " $2 }
END {
  if (bad != "") {
    printf "item-rollup: cannot sum cumulative metrics. Summing data points is valid for delta temporality only; the exporter sends\n%sSet OTEL_EXPORTER_OTLP_METRICS_TEMPORALITY_PREFERENCE=delta (the documented default).\n", bad > "/dev/stderr"
    exit 2
  }
  if (n == 0) {
    printf "item-rollup: no claude_code.token.usage or user_prompt rows in the hot store at %s.\n", ENVIRON["STORE"] > "/dev/stderr"
    exit 2
  }
  iw = width("item", iw)
  printf "Usage per work item (hot store %s)\n", ENVIRON["STORE"]
  print "Item: autonomy.work_item.url, or the ccr.session.id map for a cloud session without it. Turns: user_prompt events, less mid-turn messages. Tokens: claude_code.token.usage. No price.\n"
  fmt = "%-" iw "s  %8s  %5s  %6s  %10s  %10s  %12s  %13s  %12s\n"
  printf fmt, "item", "sessions", "cloud", "turns", "input", "output", "cacheRead", "cacheCreation", "tokens"
  for (k = 1; k <= ni; k++) {
    it = order[k]
    printf fmt, it, sessions[it], cloud[it] + 0, turns[it], tok[it, 6], tok[it, 7], tok[it, 8], tok[it, 9], tok[it, 6] + tok[it, 7] + tok[it, 8] + tok[it, 9]
  }
  if (nc > 0) {
    cw = width("ccr.session.id", cw)
    cfmt = "%-" iw "s  %-" cw "s  %6s  %10s  %10s  %12s  %13s\n"
    print "\nCloud sessions (grouped by item and ccr.session.id)"
    printf cfmt, "item", "ccr.session.id", "turns", "input", "output", "cacheRead", "cacheCreation"
    for (r = 1; r <= n; r++) {
      split(row[r], f, "\t")
      if (f[3] != "") printf cfmt, label(f[2]), f[3], f[5], f[6], f[7], f[8], f[9]
    }
  }
  if (amb != "")
    printf "\nLeft unattributed, tied to more than one item:%s\n", amb
}
