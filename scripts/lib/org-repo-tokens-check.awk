END {
  if (bad) exit 2
  for (k in count) {
    split(k, p, SUBSEP)
    a = (k in allowed) ? allowed[k] : 0
    if (count[k] > a) {
      printf "%s: %d occurrence(s) of %s (allowed %d), line(s)%s\n", p[1], count[k], p[2], a, where[k] > "/dev/stderr"
      fail++
    }
  }
  for (k in allowed) {
    c = (k in count) ? count[k] : 0
    if (c < allowed[k]) {
      split(k, p, SUBSEP)
      if (strict_stale) {
        printf "%s allows %d of %s, now %d: lower or remove the entry (--tighten-baseline)\n", p[1], allowed[k], p[2], c > "/dev/stderr"
        stale_fail++
      } else {
        printf "notice: %s allows %d of %s, now %d: lower or remove the entry\n", p[1], allowed[k], p[2], c
      }
    }
  }
  for (i = 1; i <= n_empty; i++) {
    if (strict_stale) {
      printf "check-org-repo-tokens: %s: empty allow file (0 rows); run --tighten-baseline\n", empty_files[i] > "/dev/stderr"
      stale_fail++
    } else {
      printf "notice: %s: empty allow file (0 rows); run --tighten-baseline\n", empty_files[i]
    }
  }
  if (fail) {
    printf "check-org-repo-tokens: %d file/token pair(s) name a repository of this organization in shipped plugin content. Cite it for a reader (a Pointer: or Basis: line, or a link into this repository), make the value a setting, or add a counted entry with a reason to %s.\n", fail, allow > "/dev/stderr"
    exit 1
  }
  if (stale_fail) {
    printf "check-org-repo-tokens: %d stale allow entry/file(s) under %s; run --tighten-baseline.\n", stale_fail, allow > "/dev/stderr"
    exit 1
  }
  print "check-org-repo-tokens: no unexcused organization repository token in shipped plugin content"
}
