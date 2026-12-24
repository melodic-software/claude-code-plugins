# GENERATED from lib/org-standards-citations.awk by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
function unescape(s,    out, v) {
  out = ""
  while (match(s, /%[0-9A-Fa-f][0-9A-Fa-f]/)) {
    v = HEX[tolower(substr(s, RSTART + 1, 2))]
    out = out substr(s, 1, RSTART - 1) (v >= 32 && v < 127 ? sprintf("%c", v) : substr(s, RSTART, 3))
    s = substr(s, RSTART + 3)
  }
  return out s
}
function check(cite, lo, hi,    n, P, i, k, p, q, l) {
  sub(/^[ \t]+/, "", cite); sub(/[ \t.,;:!?]+$/, "", cite)
  if (cite ~ /^[Hh][Tt][Tt][Pp][Ss]?:\/\//) return
  n = split(cite, P, /[#?]/)
  for (i = 1; i <= n; i++) {
    p = P[i]
    for (k = 0; k < 4 && (q = unescape(p)) != p; k++) p = q
    sub(/[ \t]+$/, "", p)
    if (tolower(p) ~ /\.(md|markdown)$/) for (l = lo; l <= hi; l++) print l "\037" cite "\037" p
  }
}
function tokens(s, lo,    n, W, i) {
  n = split(s, W, /[ \t`()<>"\047\[\]]+/)
  for (i = 1; i <= n; i++) check(W[i], lo, lo)
  gsub(/<[^<>]*>/, "", s)
  n = split(s, W, /[ \t`()<>"\047\[\]]+/)
  for (i = 1; i <= n; i++) check(W[i], lo, lo)
}
function line_of(off, S,    i) {
  for (i = nb; i > 1 && S[i] > off; i--) ;
  return N[i]
}
function spans(B, S,    J, i, j, r, RP, RL, rest, off, a, A, m, at, len) {
  J = B[1]; S[1] = 1
  for (i = 2; i <= nb; i++) { S[i] = length(J) + 2; J = J " " B[i] }
  r = 0; rest = J; off = 0
  while (match(rest, /`+/)) { RP[++r] = off + RSTART; RL[r] = RLENGTH; off += RSTART + RLENGTH - 1; rest = substr(rest, RSTART + RLENGTH) }
  for (i = 1; i < r; i++) for (j = i + 1; j <= r; j++) if (RL[j] == RL[i]) {
    a = RP[i] + RL[i]; check(substr(J, a, RP[j] - a), line_of(RP[i], S), line_of(RP[j], S)); break
  }
  rest = J; off = 0
  while (match(rest, /<[^<>]*>/)) {
    at = RSTART; len = RLENGTH; a = off + at
    m = split(substr(rest, at + 1, len - 2), A, /["\047=]/)
    for (i = 1; i <= m; i++) check(A[i], line_of(a, S), line_of(a + len - 1, S))
    off += at + len - 1; rest = substr(rest, at + len)
  }
}
function flush() { if (nb) { spans(B0, S0); spans(B1, S1) } nb = 0 }
BEGIN { for (i = 0; i < 256; i++) HEX[sprintf("%02x", i)] = i }
{
  line = $0
  gsub(/\037/, " ", line)
  gsub(/<[A-Za-z0-9_-]+>/, "x", line)
  if (line ~ /^[ \t\r]*$/) { flush(); next }
  N[++nb] = NR; B0[nb] = B1[nb] = line
  gsub(INVISIBLE, "", B0[nb]); gsub(INVISIBLE, " ", B1[nb])
  tokens(B0[nb], NR); tokens(B1[nb], NR)
}
END { flush() }
