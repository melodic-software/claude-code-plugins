function norm(x,   n, i, k, out, s) {
  n = split(x, s, "/"); k = 0
  for (i = 1; i <= n; i++) {
    if (s[i] == "" || s[i] == ".") continue
    if (s[i] == "..") { if (k) k--; continue }
    out[++k] = s[i]
  }
  x = ""; for (i = 1; i <= k; i++) x = x (i > 1 ? "/" : "") out[i]
  return x
}
function near(a,   n, m, i, s, t) {
  n = split(a, s, "/"); m = split(d, t, "/")
  for (i = 1; i < n && i <= m && s[i] == t[i]; i++);
  return i
}
function exact(x,   e, k) {
  split(",.ts,.tsx,.js,.mjs,.cjs,.py,.sh,.ps1,.psm1,/index.ts,/index.js,/__init__.py", e, ",")
  for (k = 1; k <= 13; k++) if ((x e[k]) in tree) return x e[k]
  return ""
}
function suffix(x,   q, best, b, s, e, k, n) {
  split(",.py,/__init__.py", e, ","); best = ""; b = -1
  for (k = 1; k <= 3; k++) {
    if (!((x e[k]) in tail)) continue
    n = split(tail[x e[k]], q, SUBSEP)
    for (s = 1; s <= n; s++) if (near(q[s]) > b || (near(q[s]) == b && length(q[s]) < length(best))) { best = q[s]; b = near(q[s]) }
  }
  return best
}
FNR == NR {
  tree[$0] = 1
  m = split($0, s, "/"); x = ""
  for (i = m; i >= 1; i--) { x = s[i] (x == "" ? "" : "/" x); tail[x] = (x in tail) ? tail[x] SUBSEP $0 : $0 }
  next
}
{
  x = $0; py = sub(/^py:/, "", x)
  sub(/^.*[$][({]?[A-Za-z_][A-Za-z0-9_]*[)}]?\//, "", x)
  if (x == "") next
  hit = ""
  if (x ~ /^\.\.?\//) hit = exact(norm(d "/" x))
  else {
    if (!py) hit = exact(norm(d "/" x))
    if (hit == "") hit = exact(norm(x))
    if (hit == "" && (py || x ~ /\.[A-Za-z0-9]+$/)) hit = suffix(norm(x))
  }
  if (hit == "" || hit == self || hit ~ ENVIRON["TESTS"] || (hit in seen)) next
  seen[hit] = 1
  print hit
  if (++n >= cap) exit
}
