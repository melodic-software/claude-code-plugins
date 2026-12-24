function max_worker(l,   k, mx) {
  mx = 0
  for (k = 0; k < workers; k++) if (wk[l, k] > mx) mx = wk[l, k]
  return mx
}
function least_worker(l,   k, best_w) {
  best_w = 0
  for (k = 1; k < workers; k++) if (wk[l, k] < wk[l, best_w]) best_w = k
  return best_w
}
function toolchain_count(l,   k, tc_cnt) {
  tc_cnt = 0
  for (k = 1; k <= nt; k++) if ((l, toolchain[k]) in has) tc_cnt++
  return tc_cnt
}
function part_makespan(l) {
  return serial_sec[l] + max_worker(l) + toolchain_count(l) * 5
}
function sim_add_makespan(l, i,   mx, tc_cnt, w, kw, grown) {
  tc_cnt = toolchain_count(l)
  split(tcs[i], w, " ")
  for (kw in w) if (w[kw] != "" && !((l, w[kw]) in has)) tc_cnt++
  mx = max_worker(l)
  if (is_serial[i]) return serial_sec[l] + raw_sec[i] + mx + tc_cnt * 5
  grown = wk[l, least_worker(l)] + raw_sec[i]
  return serial_sec[l] + (grown > mx ? grown : mx) + tc_cnt * 5
}
function sort_by_work(order, count, work_of,   di, dj, tmp) {
  for (di = 1; di <= count; di++) {
    for (dj = di + 1; dj <= count; dj++) {
      if (work_of[order[dj]] > work_of[order[di]] || (work_of[order[dj]] == work_of[order[di]] && order[dj] < order[di])) {
        tmp = order[di]; order[di] = order[dj]; order[dj] = tmp
      }
    }
  }
}
function place_suite(l, i,   w, kw) {
  load[l] += work[i]
  cnt[l]++
  items[l] = items[l] (cnt[l] > 1 ? "," : "") "\"" path[i] "\""
  dom_work[l, dom[i]] += work[i]
  if (!((l, dom[i]) in dom_seen)) {
    dom_seen[l, dom[i]] = 1
    dom_cnt[l]++
    dom_list[l, dom_cnt[l]] = dom[i]
  }
  if (fam[i] != "base") part_has_opt[l] = 1
  if (is_serial[i]) {
    serial_sec[l] += raw_sec[i]
  } else {
    wk[l, least_worker(l)] += raw_sec[i]
  }
  split(tcs[i], w, " ")
  for (kw in w) if (w[kw] != "") has[l, w[kw]] = 1
}
function place_in_range(lo, hi, i,   l, best, best_m, m) {
  best = lo
  best_m = sim_add_makespan(lo, i)
  for (l = lo + 1; l <= hi; l++) {
    m = sim_add_makespan(l, i)
    if (m < best_m || (m == best_m && load[l] < load[best])) {
      best = l
      best_m = m
    }
  }
  place_suite(best, i)
}
function critical(L,   l, t, worst) {
  worst = 0
  for (l = 0; l < L; l++) {
    t = part_makespan(l)
    if (t > worst) worst = t
  }
  return worst
}
