function norm(s) {
  sub(/\r+$/, "", s)
  if (FNR == 1 && index(s, bom) == 1) s = substr(s, length(bom) + 1)
  return s
}
function yamlish(s) {
  return s ~ /^[ \t]*$/ || s ~ /^[ \t]/ || s ~ /^#/ || s == "-" || s ~ /^- / ||
    s ~ /^[^:[:space:]][^:]*:([ \t]|$)/
}
BEGIN { bom = "\357\273\277" }
NR == FNR {
  line = norm($0)
  if (FNR == 1) { opened = (line == "---"); next }
  if (opened && !fm_end) {
    if (line == "---" || line == "...") fm_end = FNR
    else if (!yamlish(line)) opened = 0
  }
  next
}
FNR <= fm_end { next }
{ line = norm($0) }
titled {
  if (line ~ /^[ \t]*$/) next
  if (tolower(line) ~ /^run[ \t]+status[ \t]*:[ \t]*in[ \t_-]*progress[ \t]*$/) print "in-progress"
  exit
}
{
  match(line, /^ */)
  if (RLENGTH <= 3) {
    rest = substr(line, RLENGTH + 1)
    c = substr(rest, 1, 1)
    if (c == "`" || c == "~") {
      n = 0
      while (substr(rest, n + 1, 1) == c) n++
      if (n >= 3 && !fenced) { fenced = 1; fchar = c; flen = n; next }
      if (n >= 3 && c == fchar && n >= flen && substr(rest, n + 1) ~ /^[ \t]*$/) { fenced = 0; next }
    }
  }
}
!fenced && line ~ /^# / { titled = 1 }
