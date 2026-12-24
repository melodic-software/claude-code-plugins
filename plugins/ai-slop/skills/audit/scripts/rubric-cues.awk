function cue_hits(s, c,   re, n, off, st, pre, post) {
  s = tolower(s); n = 0; off = 0
  re = (c == "seam") ? "seams?" : "load[- ]bearing"
  while (match(substr(s, off + 1), re)) {
    st = off + RSTART
    pre = (st > 1) ? substr(s, st - 1, 1) : ""
    post = substr(s, st + RLENGTH, 1)
    if (pre !~ /[a-z0-9_]/ && post !~ /[a-z0-9_]/) { n++; off = st + RLENGTH - 1 } else off = st
  }
  return n
}
function unspan(s,   out, n, st, t, k) {
  out = ""
  while (match(s, /`+/)) {
    st = RSTART; n = RLENGTH; out = out substr(s, 1, st - 1)
    t = substr(s, st + n); k = 0
    while (match(substr(t, k + 1), /`+/)) {
      if (RLENGTH == n) break
      k += RSTART + RLENGTH - 1
    }
    if (RSTART && RLENGTH == n) { out = out " "; s = substr(t, k + RSTART + n) }
    else { out = out substr(s, st, n); s = t }
  }
  return out s
}
function hc_ahead(   k) {
  for (k = ln + 1; k <= nl && L[k] ~ /[^ \t]/; k++) if (index(L[k], "-->")) return 1
  return 0
}
function prose(s,   out, q, c, e, t) {
  s = unspan(s)
  t = ""
  while (match(s, /\\+</)) {
    t = t substr(s, 1, RSTART + RLENGTH - 2) (((RLENGTH - 1) % 2) ? " " : "<"); s = substr(s, RSTART + RLENGTH)
  }
  s = t s
  gsub(/\]\([ \t]*(<[^<>]*>|([^ \t()<]|\([^ \t()]*\))([^ \t()]|\([^ \t()]*\))*)?([ \t]+("[^"]*"|\047[^\047]*\047|\([^()]*\)))?[ \t]*\)/, "]", s)
  gsub(/<[A-Za-z][A-Za-z0-9+.-]+:[^ \t<>]*>|<[^ \t<>@]+@[A-Za-z0-9.-]+>/, " ", s)
  gsub(/<[A-Za-z][A-Za-z0-9-]*([ \t]+[A-Za-z_:][A-Za-z0-9_.:-]*([ \t]*=[ \t]*([^ \t"\047=<>`]+|"[^"]*"|\047[^\047]*\047))?)*[ \t]*\/?>|<\/[A-Za-z][A-Za-z0-9-]*[ \t]*>/, " ", s)
  while ((q = index(s, LQ))) s = substr(s, 1, q - 1) "\"" substr(s, q + 3)
  while ((q = index(s, RQ))) s = substr(s, 1, q - 1) "\"" substr(s, q + 3)
  if (qopen) {
    if (!(q = index(s, "\""))) return ""
    s = substr(s, q + 1); qopen = 0
  }
  out = ""
  for (;;) {
    q = index(s, "\""); c = index(s, "<!--")
    if (c && (!q || c < q)) {
      if ((e = index(substr(s, c + 2), "-->"))) { out = out substr(s, 1, c - 1) " "; s = substr(s, c + e + 4); continue }
      if ((hcb && out == "") || hc_ahead()) { s = substr(s, 1, c - 1); hcopen = 1; break }
      out = out substr(s, 1, c + 3); s = substr(s, c + 4); continue
    }
    if (!q) break
    if ((e = index(substr(s, q + 1), "\""))) { out = out substr(s, 1, q - 1) " "; s = substr(s, q + e + 1); continue }
    t = out substr(s, 1, q - 1)
    if ((t == "" || substr(t, length(t)) ~ /[ \t([{]/) && substr(s, q + 1, 1) ~ /[^ \t]/) { s = substr(s, 1, q - 1); qopen = 1; break }
    out = t " "; s = substr(s, q + 1)
  }
  return out s
}
function lead(s, bq, lists,   p, r) {
  p = 0
  for (;;) {
    r = substr(s, p + 1)
    if (match(r, /^[ \t]+/) || (bq && match(r, /^>/)) ||
      (lists && match(r, /^([-*+]|[0-9]+[.)])[ \t]/))) p += RLENGTH
    else return p
  }
}
function cue_key(w,   i) {
  w = tolower(w); sub(/^load[ _]bearing$/, "load-bearing", w)
  if (w ~ /s$/) for (i = 1; i <= nc; i++) if (substr(w, 1, length(w) - 1) == C[i]) return C[i]
  return w
}
BEGIN { nc = split("load-bearing seam", C, " "); LQ = "\342\200\234"; RQ = "\342\200\235" }
