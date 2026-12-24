function frontmatter_end(p,   line, n) {
  if ((getline line < p) <= 0) { close(p); return 0 }
  n = 1
  if (line !~ /^---[[:space:]]*$/) { close(p); return 0 }
  while ((getline line < p) > 0) {
    n++
    if (line ~ /^---[[:space:]]*$/) { close(p); return n }
  }
  close(p)
  return n
}
substr($0, 1, 1) == "\002" { order[++nfiles] = substr($0, 2); next }
substr($0, 1, 1) == "\001" { fam = substr($0, 2); fams[++nfam] = fam; next }
{
  z = index($0, "\003")
  if (z) { path = substr($0, 1, z - 1); hit = substr($0, z + 1) }
  else if ($0 ~ /^Binary file .* matches$/) { path = substr($0, 13, length($0) - 20); hit = $0 }
  else next
  c = index(hit, ":")
  if (c) { lineno = substr(hit, 1, c - 1); text = substr(hit, c + 1) } else { lineno = hit; text = hit }
  if (fam == "I27" && tolower(text) !~ brevity) next
  key = path SUBSEP fam
  if ((key SUBSEP lineno) in seen) next
  seen[key SUBSEP lineno] = 1
  hits[key] = hits[key] "\n" lineno
}
END {
  for (i = 1; i <= nfiles; i++) {
    p = order[i]
    for (f = 1; f <= nfam; f++) {
      fam = fams[f]
      key = p SUBSEP fam
      if (!(key in hits)) continue
      filtered = (body_only && fam != "I6")
      if (filtered && !(p in fm)) fm[p] = frontmatter_end(p)
      n = split(substr(hits[key], 2), ls, "\n")
      for (j = 1; j <= n; j++) {
        if (filtered && ls[j] ~ /^[0-9]+$/ && ls[j] + 0 <= fm[p]) continue
        total++
        if (mode != "count") print p ":" ls[j] ":" fam
      }
    }
  }
  if (mode == "count") print total + 0
  else if (!total) print "No instruction candidates found."
}
