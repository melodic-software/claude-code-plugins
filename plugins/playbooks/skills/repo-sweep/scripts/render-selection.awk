function bad(msg) { printf "render.sh: %s\n", msg > "/dev/stderr"; exit 1 }
{ skills[$1] = $3; order[++n] = $1 }
END {
  m = split(sel, s, ",")
  for (i = 1; i <= m; i++) {
    gsub(/^[ \t]+|[ \t]+$/, "", s[i])
    if (s[i] == "") bad("empty id in selection")
    if (!(s[i] in skills)) bad("unknown id in selection: " s[i])
    if (s[i] in chosen) bad("duplicate id in selection: " s[i])
    chosen[s[i]] = 1
  }
  print "<!-- repo-sweep:begin playbook=" pb " -->"
  for (i = 1; i <= m; i++) print "- [ ] " s[i] ": " skills[s[i]]
  print "<!-- repo-sweep:end -->"
  if (recsf == "" || m == n) exit 0
  while ((getline l < recsf) > 0) { split(l, f, "\t"); rec[f[1]] = f[2]; why[f[1]] = f[3] }
  print ""
  print "Not run:"
  for (i = 1; i <= n; i++) {
    id = order[i]
    if (id in chosen) continue
    if (!(id in rec)) print "- " id ": not selected"
    else if (rec[id] == "not-applicable") print "- " id ": not applicable, " why[id]
    else print "- " id ": not selected, recommended " rec[id] ": " why[id]
  }
}
