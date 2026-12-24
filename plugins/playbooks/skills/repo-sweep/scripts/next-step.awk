BEGIN {
  while ((getline l < logf) > 0) {
    k = split(l, t, " ")
    if (k < 2) continue
    nc++; sha[nc] = t[1]; vals[nc] = substr(l, length(t[1]) + 2); cnt[nc] = k - 1; names[nc] = " "
    for (j = 2; j <= k; j++) { sub(/@[^@]*$/, "", t[j]); names[nc] = names[nc] t[j] " " }
  }
}
NR > 1 && match($0, /^- \[[ ~xX]\] /) {
  mark = substr($0, 4, 1); rest = substr($0, 7); i = index(rest, ": ")
  if (!i) next
  id = substr(rest, 1, i - 1); tail = substr(rest, i + 2)
  if (id !~ /^[a-z0-9-]+$/) { print "state.sh: unsafe step id: " id > "/dev/stderr"; bad = 1; exit }
  if (mark ~ /[xX]/ && tail ~ ENVIRON["REPO_SWEEP_DONE_RE"]) next
  n = split(tail, s, /, */)
  for (c = 1; c <= nc; c++) {
    if (cnt[c] != n) continue
    for (j = 1; j <= n; j++) { sk = s[j]; sub(/@[^@]*$/, "", sk); if (!index(names[c], " " sk " ")) break }
    if (j > n) break
  }
  if (c <= nc) { print "untick-committed " id " " sha[c] " " vals[c]; next }
  if (mark ~ /[xX]/) { print "done-unverified " id; next }
  if (mark == "~" && !prog) prog = id
  if (mark == " " && !pend) pend = id
}
END {
  if (bad) exit 1
  if (prog) print "next " prog " in-progress"
  else if (pend) print "next " pend " pending"
}
