function fm_strip_comment(v,   n, q, i, ch) {
  n = length(v)
  if (n == 0) return v
  q = substr(v, 1, 1)
  if (q == "\"" || q == "\047") {
    i = 2
    while (i <= n) {
      ch = substr(v, i, 1)
      if (q == "\"" && ch == "\\") { i += 2; continue }
      if (ch == q) {
        if (q == "\047" && substr(v, i + 1, 1) == "\047") { i += 2; continue }
        return substr(v, 1, i)
      }
      i++
    }
    return v
  }
  if (q == "#") return ""
  if (match(v, /[[:space:]]+#/)) return substr(v, 1, RSTART - 1)
  return v
}
