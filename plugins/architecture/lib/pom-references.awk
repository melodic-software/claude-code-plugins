function tag(t,    name, closing, selfclose) {
  if (t ~ /^<[?!]/) return
  closing = (t ~ /^<\//)
  selfclose = (t ~ /\/>$/)
  name = t
  sub(/^<\/?/, "", name)
  sub(/[[:space:]\/>].*$/, "", name)
  sub(/^[^:]*:/, "", name)
  if (closing) {
    if (capkind != "" && name == capname) { emit(); capkind = "" }
    if (sp > 0) sp--
    return
  }
  if (selfclose) return
  stk[++sp] = name
  if (name == "module" && stk[sp - 1] == "modules" && (stk[sp - 2] == "project" || stk[sp - 2] == "profile")) { capkind = "module"; capname = name; cap = "" }
  else if (name == "artifactId" && sp == 2 && stk[1] == "project") { capkind = "name"; capname = name; cap = "" }
}
function emit(    v) {
  v = trim(cap)
  if (capkind == "name") { if (v != "" && !seen_name) { seen_name = 1; print "name\t" v } return }
  if (v == "" || v ~ /\$\{/) unread("<module>" v "</module>")
  else printf "module\t%s\t%s\n", v, tidy("<module>" v "</module>")
}
{
  line = $0
  sub(/\r$/, "", line)
  out = ""
  while (line != "") {
    if (incm) {
      i = index(line, "-->")
      if (!i) break
      line = substr(line, i + 3)
      incm = 0
      continue
    }
    i = index(line, "<!--")
    if (!i) { out = out line; break }
    out = out substr(line, 1, i - 1)
    line = substr(line, i + 4)
    incm = 1
  }
  rest = out
  while (match(rest, /<[^<>]*>/)) {
    if (capkind != "") cap = cap substr(rest, 1, RSTART - 1)
    t = substr(rest, RSTART, RLENGTH)
    rest = substr(rest, RSTART + RLENGTH)
    tag(t)
  }
  if (capkind != "") cap = cap rest " "
}
