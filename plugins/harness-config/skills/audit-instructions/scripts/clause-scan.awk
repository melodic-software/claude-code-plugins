function flush(   low, len, i, start, ch, nx, s) {
  if (n == 0) return
  low = tolower(para)
  if (low ~ paracue) {
    len = length(para); start = 1
    for (i = 1; i <= len; i++) {
      ch = substr(para, i, 1)
      if (ch == "." || ch == "!" || ch == "?") {
        nx = substr(para, i + 1, 1)
        if (nx == " " || nx == "\t") {
          judge(start, i)
          start = i + 1
        }
      }
    }
    if (start <= len) judge(start, len)
  }
  n = 0; para = ""
}
function names_alternative(g,   body, nseg, segs, i, seg, first, rest) {
  body = g
  gsub(/\*\*|__/, "", body)
  gsub(/; |: |, |—|–| -- /, "\n", body)
  nseg = split(body, segs, "\n")
  for (i = 2; i <= nseg; i++) {
    seg = segs[i]
    while (seg ~ /^[ \t*_[]/) seg = substr(seg, 2)
    while (1) {
      match(seg, /^[a-z']*/)
      first = substr(seg, 1, RLENGTH)
      if (first == "") break
      rest = substr(seg, RLENGTH + 1)
      if (index(transparent, " " first " ") && rest ~ /^[ \t]/) {
        seg = rest
        sub(/^[ \t]+/, "", seg)
        continue
      }
      break
    }
    if (first == "") continue
    if (index(transparent, " " first " ")) continue
    if (index(stopwords, " " first " ")) continue
    if (seg ~ cue || seg ~ /^avoid([^[:alnum:]_]|$)/) continue
    return 1
  }
  return 0
}
function judge(from, to,   s, off, g, k, line) {
  s = substr(para, from, to - from + 1)
  off = from
  while (substr(s, 1, 1) == " " || substr(s, 1, 1) == "\t") { s = substr(s, 2); off++ }
  if (s == "") return
  g = tolower(s)
  gsub(/`/, "", g)
  while (match(g, /^([-*+]|[0-9]+[.)]|>|\[[ xX]\])[ \t]*/)) g = substr(g, RLENGTH + 1)
  while (match(g, /^(\*\*\*|\*\*|\*|___|__|_)/)) g = substr(g, RLENGTH + 1)
  if (g !~ cue) return
  if (g ~ paired) return
  if (names_alternative(g)) return
  if (index(g, "→") || index(g, "->")) return
  if (g ~ rationale) return
  line = lines[1]
  for (k = 1; k <= n; k++) if (starts[k] <= off) line = lines[k]
  if (line in emitted) return
  emitted[line] = 1
  printf "%s\003%s:\n", FILENAME, line
}
{
  text = $0
  sub(/\r$/, "", text)
  lowtext = tolower(text)
  if (lowtext ~ anycue && lowtext !~ rationale) raw++
}
NR == 1 && text ~ /^---[ \t]*$/ { infm = 1; next }
infm { if (text ~ /^---[ \t]*$/) infm = 0; next }
{
  ft = text
  while (ft ~ /^ ? ? ?>/) sub(/^ ? ? ?> ?/, "", ft)
  if (match(ft, /^ ? ? ?(````*|~~~~*)/) && (infence || ft ~ /^ *~/ || substr(ft, RLENGTH + 1) !~ /`/)) {
    d = substr(ft, RSTART, RLENGTH)
    rest = substr(ft, RSTART + RLENGTH)
    gsub(/ /, "", d)
    flush()
    if (!infence) { infence = 1; fc = substr(d, 1, 1); fl = length(d) }
    else if (substr(d, 1, 1) == fc && length(d) >= fl && rest ~ /^[ \t]*$/) infence = 0
    next
  }
  if (infence) next
  if (text ~ /^ ? ? ?(==*|--*)[ \t]*$/) {
    if (n > 0 && first !~ /^[ \t]*([-*+]|[0-9]+[.)]|>)/) { n = 0; para = "" }
    else flush()
    next
  }
  if (text ~ /^[ \t]*$/ || text ~ /^[ \t]*\|/ || text ~ /\|[ \t]*$/ || text ~ /^[ \t]*#/ || text ~ /^[ \t]*<!--/) { flush(); next }
  if (text ~ /^[ \t]*([-*+]|[0-9]+[.)])[ \t]/) flush()
  if (n == 0) { para = text; first = text; n = 1; starts[1] = 1; lines[1] = NR }
  else { para = para " "; n++; starts[n] = length(para) + 1; lines[n] = NR; para = para text }
}
END { flush(); printf "\004%d\n", raw }
