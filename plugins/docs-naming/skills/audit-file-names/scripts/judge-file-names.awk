BEGIN {
  re = ENVIRON["INV_REGEX"]
  n = split(ENVIRON["INV_BASENAMES"], a, "\n"); for (i = 1; i <= n; i++) if (a[i] != "") bases[a[i]] = 1
  n = split(ENVIRON["INV_EXTENSIONS"], a, "\n"); for (i = 1; i <= n; i++) if (a[i] != "") exts[a[i]] = 1
}
function propose(b) {
  b = tolower(b)
  gsub(/[_ ]/, "-", b)
  gsub(/-+/, "-", b)
  sub(/^-/, "", b)
  if (match(b, /-\.[^.]*$/)) b = substr(b, 1, RSTART - 1) substr(b, RSTART + 1)
  sub(/-$/, "", b)
  return b
}
{
  tag = substr($0, 1, 1)
  path = substr($0, 3)
}
tag == "P" { by_path[path] = 1; next }
tag == "R" { by_root[path] = 1; next }
tag == "T" {
  low = tolower(path)
  if (!(low in first)) first[low] = path
  else if (!(low in second)) second[low] = path
  if (index(path, "/")) top[tolower(substr(path, 1, index(path, "/") - 1))] = 1
  next
}
{
  scanned++
  base = path; sub(/.*\//, "", base)
  ext = ""
  if (index(base, ".")) { ext = base; sub(/.*\./, "", ext) }
  if (path in by_path) { print "EXEMPT\t" path "\texempt_paths"; next }
  if (path in by_root) { print "EXEMPT\t" path "\troot exempt_paths"; next }
  if (base in bases) { print "EXEMPT\t" path "\texempt_basenames"; next }
  if (ext != "" && (ext in exts)) { print "EXEMPT\t" path "\texempt_extensions"; next }
  if (base ~ re) next
  pb = propose(base)
  if (pb == "" || pb == base) { print "EXEMPT\t" path "\tno-legal-proposal"; next }
  proposed = pb
  if (index(path, "/")) { proposed = path; sub(/[^\/]*$/, "", proposed); proposed = proposed pb }
  old[++n_off] = path
  new[n_off] = proposed
}
END {
  for (i = 1; i <= n_off; i++) {
    f = tolower(new[i])
    twin = ""
    if (f in first) twin = (first[f] != old[i]) ? first[f] : ((f in second) ? second[f] : "")
    if (twin != "") print "COLLISION\t" new[i] "\t" twin
    else if (f in top) print "COLLISION\t" new[i] "\ta directory already folds to this path"
  }
  for (i = 1; i <= n_off; i++) print "PAIR\t" old[i] "\t" new[i]
  print "COUNT\t" scanned + 0
}
