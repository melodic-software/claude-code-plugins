END {
  if (bad) exit 2
  for (i = 1; i <= n_order; i++) {
    k = order[i]
    split(k, p, SUBSEP)
    s = shard_of(p[1])
    c = (k in count) ? count[k] : 0
    if (c <= 0) {
      dirty[s] = 1
      continue
    }
    next_val = (c < allowed[k]) ? c : allowed[k]
    if (next_val < allowed[k]) dirty[s] = 1
    printf "%s\t%s\t%s\t%d\t%s\n", s, p[1], p[2], next_val, reason[k] > out_tsv
  }
  for (s in dirty) print s > changed_out
  close(out_tsv)
  close(changed_out)
}
