function unquote(v,   out, i, c, last) {
  if (substr(v, 1, 1) != "\"") return v
  v = substr(v, 2, length(v) - 2)
  if (index(v, "\\") == 0) return v
  out = ""
  last = length(v)
  for (i = 1; i <= last; i++) {
    c = substr(v, i, 1)
    if (c == "\\" && i < last) { i++; c = substr(v, i, 1) }
    out = out c
  }
  return out
}
# Joined, not gsub: awks differ on a backslash in a gsub replacement (https://www.gnu.org/software/gawk/manual/html_node/Gory-Details.html).
function md(v,   n, parts, i, out) {
  n = split(v, parts, "|")
  out = parts[1]
  for (i = 2; i <= n; i++) out = out "\\|" parts[i]
  return out
}
