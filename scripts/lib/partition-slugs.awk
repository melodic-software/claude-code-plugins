function sanitize_slug(s) {
  s = tolower(s)
  gsub(/[^a-z0-9-]+/, "-", s)
  gsub(/-+/, "-", s)
  sub(/^-+/, "", s)
  sub(/-+$/, "", s)
  if (s == "" || s ~ /^[0-9]/) s = "part-" s
  if (length(s) > 28) {
    s = substr(s, 1, 28)
    sub(/-+$/, "", s)
  }
  return s
}
function slug_for(l,   k, d, d1, d2, w1, w2, base_s, cand, suf) {
  if (cnt[l] == 0) {
    trace_idx++
    return "trace-" trace_idx
  }
  d1 = ""; d2 = ""; w1 = -1; w2 = -1
  for (k = 1; k <= dom_cnt[l]; k++) {
    d = dom_list[l, k]
    if (dom_work[l, d] > w1 || (dom_work[l, d] == w1 && d < d1)) {
      w2 = w1; d2 = d1; w1 = dom_work[l, d]; d1 = d
    } else if (dom_work[l, d] > w2 || (dom_work[l, d] == w2 && d < d2)) {
      w2 = dom_work[l, d]; d2 = d
    }
  }
  if (dom_cnt[l] == 1) {
    base_s = d1
  } else if (part_has_opt[l] && ((d1 == "media-and-video" && d2 == "harness-ops") || (d1 == "harness-ops" && d2 == "media-and-video"))) {
    base_s = "media-and-harness"
  } else if (dom_cnt[l] == 2 && length(d1 "-" d2) <= 28) {
    base_s = d1 "-" d2
  } else {
    base_s = d1
  }
  base_s = sanitize_slug(base_s)
  cand = base_s
  suf = 2
  while (cand in used_slug) {
    cand = base_s "-" suf
    suf++
  }
  used_slug[cand] = 1
  return cand
}
