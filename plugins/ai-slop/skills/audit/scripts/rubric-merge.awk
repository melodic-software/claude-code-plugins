function add(list, b) { return list == "" ? b : list "," b }
function last(s, t,   p, k) {
  p = 0
  while ((k = index(substr(s, p + 1), t)) > 0) p += k
  return p
}
function quoted(s,   i) {
  i = index(s, "\""); if (!i) return ""
  s = substr(s, i + 1)
  i = last(s, "\" --"); if (!i) i = last(s, "\"")
  return i ? substr(s, 1, i - 1) : s
}
BEGIN {
  MJ = "rule-abstract-metaphor-jargon"; cf = ENVIRON["RF_CUES"]; DECLINED = ENVIRON["RF_DECLINED"]
  if (ENVIRON["RF_STALE"] != "") print "2\tconsistency: cues.txt stale reason=digest"
  if (cf != "") {
    have = 1
    while ((getline line < cf) > 0) {
      sub(/\r$/, "", line); split(line, a, " ")
      if (line ~ /^cue=/) sat[substr(a[1], 5)] = (a[4] == "saturated=yes")
      else if (line ~ /^batch=/) occ[substr(a[1], 7), substr(a[2], 5)] = substr(a[3], 13) + 0
    }
    close(cf)
  }
}
function report(   i) {
  if (mj != "") for (i = 1; i <= nc; i++) if (cue_hits(quoted(mj), C[i])) rep[b, C[i]] = 1
  mj = ""
}
{
  t = index($0, "\t"); b = substr($0, 1, t - 1); f = substr($0, t + 1)
  B[++nb] = b; mj = ""
  while ((getline line < f) > 0) {
    sub(/\r$/, "", line)
    if (mj != "" && line ~ /^[ \t]+[^ \t]/ && line !~ /^[ \t]*- L[0-9]+ rule-/) {
      sub(/^[ \t]+/, "", line); mj = mj " " line; continue
    }
    report()
    if (line ~ /^- L[0-9]+ rule-[a-z0-9-]+:/) {
      split(line, a, " "); r = a[3]; sub(/:$/, "", r); total[r]++
      if (r == MJ) mj = line
    } else if (line ~ DECLINED) {
      if (split(line, a, " ") > 4 && a[4] !~ /^reason=/) { a[3] = a[3] " " a[4]; a[4] = a[5] }
      a[3] = cue_key(a[3])
      dec[b, a[2], a[3]] = 1
      k = a[2] " " a[3] " " a[4]
      if ((b, k) in once) continue
      once[b, k] = 1
      dl[k] = add(dl[k], b)
    }
  }
  report(); close(f)
}
END {
  if (have) {
    for (i = 1; i <= nc; i++) {
      c = C[i]; r1 = r3 = ""
      for (j = 1; j <= nb; j++) {
        b = B[j]
        if (sat[c] && rep[b, c]) r1 = add(r1, b)
        if (occ[b, c] > 0 && !rep[b, c] && !((b, MJ, c) in dec)) r3 = add(r3, b)
      }
      if (r1 != "") { print "2\tconsistency: " MJ " cue=" c " saturated=yes reported_in=" r1; flag[MJ] = 1 }
      if (r3 != "") { print "2\tconsistency: " MJ " cue=" c " unaccounted_in=" r3; flag[MJ] = 1 }
    }
    for (k in dl) {
      split(k, a, " ")
      if (a[3] == "reason=saturated" && !((a[2] in sat) && sat[a[2]])) {
        print "2\tconsistency: " a[1] " cue=" a[2] " saturated=no declined_in=" dl[k]; flag[a[1]] = 1
      }
    }
  }
  for (r in total) print "1\trule_total: " r "=" total[r] ((r in flag) ? " consistency=flagged" : "")
  for (k in dl) print "3\tdeclined_total: " k " batches=" dl[k]
}
