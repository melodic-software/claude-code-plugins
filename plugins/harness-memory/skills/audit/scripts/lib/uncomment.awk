function uncomment(s,   p, q, out) {
  while ((p = index(s, "<!--")) > 0) {
    out = out substr(s, 1, p - 1)
    q = index(substr(s, p + 4), "-->")
    if (q == 0) { incomment = 1; pending = substr(s, p) "\n"; return out }
    s = substr(s, p + q + 6)
  }
  return out s
}
