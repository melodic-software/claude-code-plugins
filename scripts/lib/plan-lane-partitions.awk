{
  if ($4 ~ /["\\]/) { print "plan-test-lanes: a suite path carries a quote or a backslash: " $4 > "/dev/stderr"; bad = 1; exit }
  n++
  work[n] = $1 + 0
  raw_sec[n] = $2 + 0
  is_serial[n] = $3 + 0
  path[n] = $4
  tcs[n] = $5
  fam[n] = $6
  dom[n] = $7
  total += work[n]
  if (!(fam[n] in fam_work)) fam_names[++nfam] = fam[n]
  fam_work[fam[n]] += work[n]
  fam_cnt[fam[n]]++
  if (fam[n] == "base") base_dom_work[dom[n]] += work[n]
}
END {
  if (bad) exit 2
  if (n == 0 && least < 1) {
    printf "%s=false\n%s_partitions=[\"none\"]\n%s_plan={}\n%s_needs={}\n", lane, lane, lane, lane
    printf "%s: nothing selected\n", lane > "/dev/stderr"
    exit 0
  }
  nt = split(tc_order, toolchain, " ")
  parts = 0
  if (n) {
    parts = int((total + budget - 1) / budget)
    if (force || parts > cap) parts = cap
    if (parts > n) parts = n
    if (parts < 1) parts = 1
    most = parts
    shortest = -1
    for (l = most; l >= 1; l--) for (pooled = 0; pooled <= 1; pooled++) {
      pool_small_families = pooled
      path_seconds = critical(assign(l))
      if (shortest < 0 || path_seconds < shortest || (path_seconds == shortest && l < parts)) {
        shortest = path_seconds; parts = l; best_pooled = pooled
      }
    }
    pool_small_families = best_pooled
    assign(parts)
  }
  if (parts < least) parts = least
  partsj = ""; planj = ""; needsj = ""; loads = ""
  delete used_slug; trace_idx = 0
  for (l = 0; l < parts; l++) {
    slug = slug_for(l)
    s = ""
    for (k = 1; k <= nt; k++) if ((l, toolchain[k]) in has) s = s " " toolchain[k]
    sub(/^ /, "", s)
    partsj = partsj (l ? "," : "") "\"" slug "\""
    planj = planj (l ? "," : "") "\"" slug "\":[" items[l] "]"
    needsj = needsj (l ? "," : "") "\"" slug "\":\"" s "\""
    loads = loads (l ? " " : "") slug "=" (load[l] + 0) "s/" (cnt[l] + 0)
  }
  printf "%s=true\n%s_partitions=[%s]\n%s_plan={%s}\n%s_needs={%s}\n", lane, lane, partsj, lane, planj, lane, needsj
  printf "%s: %d suite(s), %d suite-seconds, %d partition(s): %s\n", lane, n, total, parts, loads > "/dev/stderr"
}
