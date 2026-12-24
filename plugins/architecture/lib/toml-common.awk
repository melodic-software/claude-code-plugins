function count(s, d) { return gsub(d, "", s) }
function skip_quoted(s, i,    c, q, n) {
  q = substr(s, i, 1); n = length(s)
  for (i++; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "\\" && q == dq) i++
    else if (c == q) break
  }
  return i
}
function cut_comment(s,    i, c, n) {
  n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == dq || c == sq) i = skip_quoted(s, i)
    else if (c == "#") return substr(s, 1, i - 1)
  }
  return s
}
function depth(s,    i, c, n, d) {
  d = 0; n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == dq || c == sq) i = skip_quoted(s, i)
    else if (c == "[" || c == "{") d++
    else if (c == "]" || c == "}") d--
  }
  return d
}
function section_name(s) {
  sub(/^\[[[:space:]]*/, "", s)
  sub(/[[:space:]]*\].*$/, "", s)
  gsub(/[[:space:]"]/, "", s)
  gsub(sq, "", s)
  return s
}
function split_pair(s) {
  if (!match(s, /^("[^"]*"|[A-Za-z0-9_.-]+)[[:space:]]*=/)) return 0
  k = trim(substr(s, 1, RLENGTH - 1))
  v = trim(substr(s, RLENGTH + 1))
  gsub(/^"|"$/, "", k)
  return 1
}
function unquote(v) {
  if (v ~ /^"[^"]*"$/ || v ~ ("^" sq "[^" sq "]*" sq "$")) return substr(v, 2, length(v) - 2)
  return ""
}
function elem_row(mode, value, item) { printf "%s\t%s\t%s\n", mode, value, tidy((mode == "member" ? "members" : mode) " " item) }
function elems(text, mode,    i, c, n, start, item) {
  text = trim(text)
  sub(/^\[/, "", text)
  sub(/\]$/, "", text)
  n = length(text)
  i = 1
  while (i <= n) {
    c = substr(text, i, 1)
    if (c ~ /[[:space:],]/) { i++; continue }
    if (c != dq && c != sq) { unread(trim(substr(text, i))); return }
    start = i
    i = skip_quoted(text, i)
    item = substr(text, start, i - start + 1)
    elem(mode, substr(item, 2, length(item) - 2), item)
    i++
  }
}
{
  line = $0
  sub(/\r$/, "", line)
  if (inml != "") { if (count(line, inml) % 2 == 1) inml = ""; next }
  s = trim(cut_comment(line))
  if (count(s, dq dq dq) % 2 == 1) inml = dq dq dq
  else if (count(s, sq sq sq) % 2 == 1) inml = sq sq sq
  if (acc != "") {
    acc = acc " " s
    if (depth(acc) <= 0) { gsub(/[[:space:]]+/, " ", acc); finish() }
    next
  }
  if (s == "") next
}
