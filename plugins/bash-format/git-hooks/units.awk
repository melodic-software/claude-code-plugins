function norm(p,   n, i, a, o, k, r) {
  n = split(p, a, "/"); k = 0
  for (i = 1; i <= n; i++) {
    if (a[i] == "." || (a[i] == "" && i > 1)) continue
    if (a[i] == ".." && k > 0 && o[k] != ".." && o[k] != "") { k--; continue }
    o[++k] = a[i]
  }
  r = ""
  for (i = 1; i <= k; i++) r = r (i > 1 ? "/" : "") o[i]
  return r == "" ? "." : r
}
function cands(dir, v) {
  if (v == "" || v == "/dev/null") return ""
  if (v ~ /^\// || v ~ /^[A-Za-z]:[\\\/]/) return norm(v)
  return norm(dir "/" v) "\t" norm(cwd "/" v)
}
function scan(p, from,   line, got, n, dir, v, t, list) {
  dir = p
  if (!sub(/\/[^\/]*$/, "", dir)) dir = "."
  if (dir == "") dir = "/"
  n = 0; list = ""
  while ((got = (getline line < from)) > 0) {
    n++; v = ""
    if (line ~ /^[ \t]*#[ \t]*shellcheck[ \t]/) {
      if (match(line, /[ \t]source=[^ \t]+/)) v = substr(line, RSTART + 8, RLENGTH - 8)
    } else if (match(line, /^[ \t]*(source|\.)[ \t]+[^ \t;&|)]+/)) {
      t = substr(line, RSTART, RLENGTH)
      sub(/^[ \t]*(source|\.)[ \t]+/, "", t)
      if (t !~ /[$`]/) { gsub(/["\047]/, "", t); v = t }
    }
    v = cands(dir, v)
    if (v != "") list = list (list == "" ? "" : "\n") v
  }
  close(from)
  lines[p] = got < 0 && n == 0 ? -1 : n
  srcs[p] = list
}
function unit(p, from,   t, ng, g, i, nc, c, j) {
  if (p in seen) return 0
  seen[p] = 1
  if (from != p || !(p in lines)) scan(p, from)
  if (lines[p] < 0) return 0
  t = lines[p]
  ng = split(srcs[p], g, "\n")
  for (i = 1; i <= ng; i++) {
    nc = split(g[i], c, "\t")
    for (j = 1; j <= nc; j++) {
      if (!(c[j] in lines)) scan(c[j], c[j])
      if (lines[c[j]] >= 0) { t += unit(c[j], c[j]); break }
    }
  }
  return t
}
BEGIN {
  for (a = 1; a < ARGC; a++) {
    split("", seen)
    p = norm(ARGV[a])
    print unit(p, a == 1 && text != "" ? text : p)
  }
}
