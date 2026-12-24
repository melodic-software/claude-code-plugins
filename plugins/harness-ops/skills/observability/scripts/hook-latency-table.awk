BEGIN {
  load_budgets()
  fmt = "%-1s %-8s %-18s %7s %6s %7s %7s %7s %6s %7s %5s  %s\n"
  flagged = 0
}
NR == 1 {
  if ($3 == "") {
    printf "hook-latency: no hook_execution_complete rows since %s UTC\n", $1 > "/dev/stderr"
    empty = 1
    exit
  }
  printf "Hook latency since %s UTC (store %s)\n", $1, ENVIRON["STORE"]
  if ($2 > $1)
    printf "warning: the oldest hot fire is %s UTC; older fires sit in the cold tier (clean compacts after CC_OTEL_RETENTION_DAYS) and are not included.\n", $2
  print "p95 budgets: judgment, derived from lib/references/hook-budget.md 'after at S=80 ms' table; other events report-only."
  printf "slope flag (judgment): >= %s sessions with >= %s fires, sign-test z >= 1.645, median slope >= max(100 ms, 0.5 x p50).\n\n", min_sessions, min_fires
  printf fmt, "", "lane", "hook_event", "fires", "sess", "p50", "p95", "budget", "slope_n", "slope", "pos", "reason"
}
{
  b = ($4 in budget) ? budget[$4] : ""
  reason = flag_reason(b)
  if (reason != "") flagged++
  printf fmt, (reason ? "!" : ""), $3, $4, $5, $6, $7, $8, (b == "" ? "n/a" : b), $9, ($10 == "" ? "-" : $10), $11, reason
}
END { exit(empty ? 2 : flagged ? 1 : 0) }
