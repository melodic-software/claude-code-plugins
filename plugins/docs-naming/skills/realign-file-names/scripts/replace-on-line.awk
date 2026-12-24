function namechar(c) { return (c ~ /[A-Za-z0-9_-]/) }
BEGIN {
  ln = ENVIRON["AR_LN"] + 0
  from = ENVIRON["AR_FROM"]
  to = ENVIRON["AR_TO"]
  anchored = ENVIRON["AR_ANCHORED"] + 0
  prefix_re = ENVIRON["AR_PREFIX_RE"]
  suffix_re = ENVIRON["AR_SUFFIX_RE"]
  exclude_prefix_re = ENVIRON["AR_EXCLUDE_PREFIX_RE"]
}
NR == ln {
  n = 0
  out = ""
  rest = $0
  seen = ""
  while ((p = index(rest, from)) > 0) {
    before = (p > 1 ? substr(rest, p - 1, 1) : (length(seen) > 0 ? substr(seen, length(seen), 1) : ""))
    after = substr(rest, p + length(from), 1)
    ok = 1
    if (prefix_re != "" && (seen substr(rest, 1, p - 1)) !~ prefix_re) { ok = 0 }
    if (suffix_re != "" && substr(rest, p + length(from)) !~ suffix_re) { ok = 0 }
    if (exclude_prefix_re != "" && (seen substr(rest, 1, p - 1)) ~ exclude_prefix_re) { ok = 0 }
    if (anchored == 1) {
      if (before != "" && namechar(before)) { ok = 0 }
      if (after != "" && namechar(after)) { ok = 0 }
    }
    if (ok == 1) {
      out = out substr(rest, 1, p - 1) to
      n++
    } else {
      out = out substr(rest, 1, p - 1) from
    }
    seen = seen substr(rest, 1, p + length(from) - 1)
    rest = substr(rest, p + length(from))
  }
  $0 = out rest
  if (n == 0) { print "ZERO" > "/dev/stderr" }
}
{ print }
