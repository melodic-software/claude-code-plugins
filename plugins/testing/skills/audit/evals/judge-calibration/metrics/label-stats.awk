function wilson(x, t,   p, d, c, h, lo, hi) {
  if (!t) return "NA (0/0)"
  p = x / t; d = 1 + Z * Z / t
  c = (p + Z * Z / (2 * t)) / d
  h = Z * sqrt(p * (1 - p) / t + Z * Z / (4 * t * t)) / d
  lo = c - h; hi = c + h
  if (lo < 0) lo = 0
  if (hi > 1) hi = 1
  return sprintf("%.4f [%.4f, %.4f] (%d/%d)", p, lo, hi, x, t)
}
function share(x, t) { return t ? sprintf("%.4f (%d/%d)", x / t, x, t) : "NA (0/0)" }
function header(names,   i, k, n) {
  for (i = 1; i <= NF; i++) { col[$i] = i; if ($i ~ /_label$/ && $i != "reference_label") R[++nr] = $i }
  n = split(names, k, " ")
  for (i = 1; i <= n; i++) if (!(k[i] in col)) { print "metrics.sh: no " k[i] " column in " FILENAME > "/dev/stderr"; BAD = 2; exit 2 }
}
BEGIN { FS = "\t"; Z = 1.959964; split("FLAG PASS UNKNOWN", L, " ") }
