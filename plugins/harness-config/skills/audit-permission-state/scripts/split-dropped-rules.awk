function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
function is_rule(s,   open, i, c, depth) {
  if (s !~ /^[A-Za-z_][A-Za-z0-9_]*(\(|$)/) return 0
  open = index(s, "(")
  if (open == 0) return s ~ /^[A-Za-z_][A-Za-z0-9_]*$/
  depth = 0
  for (i = open; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "(") depth++
    else if (c == ")") { depth--; if (depth == 0) return i == length(s) }
  }
  return 0
}
{
  line = $0
  if (line !~ /[^ \t]/) next
  n_ok = 0; rule = ""
  start = 1
  while ((p = index(substr(line, start), " from ")) > 0) {
    at = start + p - 1
    cand = trim(substr(line, 1, at - 1))
    tail = substr(line, at + 6)
    if (is_rule(cand) && tail ~ /[^ \t]/) { n_ok++; rule = cand }
    start = at + 1
  }
  if (n_ok == 1) print "OK\t" rule
  else print "AMBIGUOUS\t" line
}
