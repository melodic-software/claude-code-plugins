# Remove every complete comment from s, each ending at the first `-->` after its
# own opener. An opener with no close takes the rest of s and arms `incomment`,
# holding the raw remainder so an unterminated block still counts at EOF.
function uncomment(s,   p, q, out) {
  while ((p = index(s, "<!--")) > 0) {
    out = out substr(s, 1, p - 1)
    q = index(substr(s, p + 4), "-->")
    if (q == 0) { incomment = 1; pending = substr(s, p) "\n"; return out }
    s = substr(s, p + q + 6)
  }
  return out s
}
