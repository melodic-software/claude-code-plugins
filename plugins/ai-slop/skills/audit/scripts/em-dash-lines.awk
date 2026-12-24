function fchar(s) {
  if (substr(s, 1, 3) == "```") return "`"
  if (substr(s, 1, 3) == "~~~") return "~"
  return ""
}
function process_line(line, lno,   t, ind, c, m, sp) {
  if (line ~ /^[ \t]*<!-- ai-slop-ignore-file(:[^>]*)? -->[ \t]*$/) { n = 0; ls = ""; stopped = 1; return }
  if (gen) { if (line ~ /^[ \t]*<!-- END GENERATED:[^>]*-->[ \t]*$/) gen = 0; return }
  t = line
  sub(/^ +/, "", t)
  ind = length(line) - length(t)
  if (fence != "" && fcol > 0 && t != "" && ind < fcol) fence = ""
  if (fence != "") {
    if (fchar(t) == fence && ind <= fcol + 3) fence = ""
    return
  }
  c = ""
  if (ind <= 3) {
    c = fchar(t)
    fcol = 0
    if (c == "" && match(t, /^([-*+]|[0-9]+[.)])/) && RLENGTH <= 10) {
      m = RLENGTH
      sp = 0
      while (substr(t, m + sp + 1, 1) == " ") sp++
      if (sp >= 1 && sp <= 4) {
        c = fchar(substr(t, m + sp + 1))
        if (c != "") fcol = ind + m + sp
      }
    }
  }
  if (c != "") { fence = c; return }
  if (line ~ /^[ \t]*<!-- BEGIN GENERATED:[^>]*-->[ \t]*$/) { gen = 1; return }
  if (line ~ /^[ \t]*<!-- ai-slop-ignore-start(:[^>]*)? -->[ \t]*$/) { block = 1; return }
  if (line ~ /^[ \t]*<!-- ai-slop-ignore-end(:[^>]*)? -->[ \t]*$/) { block = 0; return }
  if (block) return
  gsub(/`[^`]*`/, "", line)
  if (line ~ /<!-- ai-slop-ignore(:[^>]*)? -->/) return
  if (index(line, em)) { n++; ls = ls "," lno }
}
function done_file(   i) {
  if (cur == "") return
  if (in_fm && fm_n > 0) {
    for (i = 1; i <= fm_n && !stopped; i++) process_line(fm_buf[i], fm_ln[i])
  }
  printf "%s\t%d\t%s\n", cur, n, (ls == "" ? "-" : substr(ls, 2))
}
BEGIN { em = "\342\200\224" }
FNR == 1 { done_file(); cur = FILENAME; n = 0; ls = ""; fence = ""; fcol = 0; block = 0; gen = 0; stopped = 0; in_fm = 0; fm_n = 0 }
stopped { nextfile }
{ line = $0; sub(/\r$/, "", line) }
FNR == 1 && line ~ /^(\357\273\277)?---[ \t]*$/ { in_fm = 1; fm_n = 1; fm_buf[1] = line; fm_ln[1] = 1; next }
in_fm {
  if (line ~ /^(---|\.\.\.)[ \t]*$/) { in_fm = 0; fm_n = 0; next }
  fm_n++; fm_buf[fm_n] = line; fm_ln[fm_n] = FNR; next
}
{ process_line(line, FNR); if (stopped) nextfile }
END { done_file() }
