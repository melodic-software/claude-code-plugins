function rendered(s,   p, o, k, c, n, seg, i) {
  sub(/\r$/, "", s)
  while ((p = index(s, "](")) > 0) {
    o = 0
    for (k = p - 1; k >= 1; k--) if (substr(s, k, 1) == "[") { o = k; break }
    c = index(substr(s, p + 2), ")")
    if (!o || !c) break
    s = substr(s, 1, o - 1) substr(s, o + 1, p - o - 1) substr(s, p + 2 + c)
  }
  n = split(s, seg, "`")
  s = ""
  for (i = 1; i <= n; i++) {
    if (i % 2) gsub(/\*\*/, "", seg[i])
    s = s (i > 1 ? "`" : "") seg[i]
  }
  if (s ~ /^[ \t]*\|/) {
    if (s ~ /^[ \t|:-]+$/) return ""
    sub(/^[ \t]*\|/, "", s)
    sub(/\|[ \t]*$/, "", s)
    gsub(/[ \t]*\|[ \t]*/, " | ", s)
  }
  gsub(/[ \t]+/, " ", s)
  sub(/^ /, "", s)
  sub(/ $/, "", s)
  return s
}
function words(s, set,   n, i, w, t) {
  n = split(tolower(s), w, /[^a-z0-9]+/)
  t = 0
  for (i = 1; i <= n; i++) if (w[i] != "" && !(w[i] in set)) { set[w[i]] = 1; t++ }
  return t
}
{
  line = rendered($0)
  if (line == "") next
  lines[++nl] = line
  joined = joined (joined == "" ? "" : " ") line
}
END {
  quote = ENVIRON["QC_QUOTE"]
  gsub(/[ \t\r\n]+/, " ", quote)
  sub(/^ /, "", quote)
  sub(/ $/, "", quote)
  if (quote != "" && index(joined, quote)) { print "verified"; exit }
  words(quote, want)
  best = ""
  top = 0
  for (i = 1; i <= nl; i++) {
    rest = lines[i]
    while (rest != "") {
      if (match(rest, /[.!?] /)) {
        sentence = substr(rest, 1, RSTART)
        rest = substr(rest, RSTART + 2)
      } else {
        sentence = rest
        rest = ""
      }
      delete got
      words(sentence, got)
      score = 0
      for (w in got) if (w in want) score++
      if (score > top) { top = score; best = sentence }
    }
  }
  if (best == "") best = "(no sentence in the section shares a word with the quote)"
  print "drift\t" best
}
