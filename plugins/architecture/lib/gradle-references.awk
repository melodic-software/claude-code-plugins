BEGIN { sq = "\047"; dq = "\"" }
function strip(line,    i, c, q, n, out) {
  out = ""; q = ""; n = length(line); i = 1
  while (i <= n) {
    c = substr(line, i, 1)
    if (blk) { if (c == "*" && substr(line, i + 1, 1) == "/") { blk = 0; i += 2 } else i++; continue }
    if (q != "") {
      out = out c
      if (c == "\\") { out = out substr(line, i + 1, 1); i += 2; continue }
      if (c == q) q = ""
      i++
      continue
    }
    if (c == dq || c == sq) { q = c; out = out c; i++; continue }
    if (c == "/" && substr(line, i + 1, 1) == "/") break
    if (c == "/" && substr(line, i + 1, 1) == "*") { blk = 1; out = out " "; i += 2; continue }
    out = out c; i++
  }
  return out
}
function depth(s,    i, c, q, n, d) {
  q = ""; d = 0; n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (q != "") { if (c == "\\") i++; else if (c == q) q = "" }
    else if (c == dq || c == sq) q = c
    else if (c == "(") d++
    else if (c == ")") d--
  }
  return d
}
function quoted_items(text,    i, c, q, n, start, item) {
  nl = 0; bad = 0; n = length(text); i = 1
  while (i <= n) {
    c = substr(text, i, 1)
    if (c ~ /[[:space:],()]/) { i++; continue }
    if (c != dq && c != sq) { bad = 1; i++; continue }
    q = c; start = i
    for (i++; i <= n; i++) {
      c = substr(text, i, 1)
      if (c == "\\") i++
      else if (c == q) break
    }
    item = substr(text, start + 1, i - start - 1)
    if (q == dq && item ~ /\$/) bad = 1
    else lit[++nl] = item
    i++
  }
}
function finish(    t, d, i) {
  t = acc
  sub(/^include[[:space:]]*/, "", t)
  quoted_items(t)
  d = tidy(acc)
  for (i = 1; i <= nl; i++) printf "include\t%s\t%s\n", lit[i], d
  if (bad || nl == 0) unread(d)
  acc = ""
}
function complete() { return accparen ? depth(acc) <= 0 : acc !~ /,$/ }
function settings_line(s,    rest) {
  if (s ~ /(\.each|\.eachDir|\.forEach|\.collect|\.findAll)([[:space:](]|$)/ || s ~ /^(for|while)[[:space:]]*\(/) { unread(s); return }
  if (s ~ /^project[[:space:]]*\(.*\)[[:space:]]*\.(projectDir|buildFileName|name)/) { unread(s); return }
  if (s ~ /^apply.*from[[:space:]]*[:=]/) { unread(s); return }
  if (s ~ /^include[[:space:](]/) {
    rest = s
    sub(/^include[[:space:]]*/, "", rest)
    accparen = (rest ~ /^\(/)
    acc = s
    if (complete()) finish()
    return
  }
  if (s ~ /(^|[^[:alnum:]_.$"\047])include(Flat|Build)?[[:space:](]/) unread(s)
}
function build_line(s,    rest, p, i, c, q, d, a, item, ok) {
  if (s ~ /(^|[^[:alnum:]_.$"\047])projects\.[A-Za-z_]/) unread(s)
  rest = s
  while (match(rest, /(^|[^[:alnum:]_$])project[[:space:]]*\(/)) {
    p = RSTART + RLENGTH
    q = ""; d = 1; ok = 0
    for (i = p; i <= length(rest); i++) {
      c = substr(rest, i, 1)
      if (q != "") { if (c == "\\") i++; else if (c == q) q = "" }
      else if (c == dq || c == sq) q = c
      else if (c == "(") d++
      else if (c == ")" && --d == 0) { ok = 1; break }
    }
    if (!ok) { unread(s); return }
    a = trim(substr(rest, p, i - p))
    rest = substr(rest, i + 1)
    if (rest ~ /^[[:space:]]*\./) { unread(s); continue }
    sub(/^path[[:space:]]*[:=][[:space:]]*/, "", a)
    if (match(a, /^"[^"]*"/) || match(a, "^" sq "[^" sq "]*" sq)) {
      item = substr(a, 2, RLENGTH - 2)
      if (substr(a, 1, 1) == dq && item ~ /\$/) unread(s)
      else printf "project\t%s\t%s\n", item, tidy(s)
    } else unread(s)
  }
}
{
  line = $0
  sub(/\r$/, "", line)
  s = trim(strip(line))
  if (s == "") next
  if (acc != "") {
    acc = acc " " s
    if (complete()) finish()
    next
  }
  if (kind == "settings") settings_line(s)
  else build_line(s)
}
END { if (acc != "") unread("<unterminated include> " acc) }
