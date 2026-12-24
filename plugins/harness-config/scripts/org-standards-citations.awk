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
    if (tolower(p) ~ /\.(md|markdown)$/) for (l = lo; l <= hi; l++) {
      CITED[++cited] = l; CITE[cited] = cite "\037" p
    }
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
function indent_of(s,    i, c, col) {
  for (i = 1; (c = substr(s, i, 1)) == " " || c == "\t"; i++) col = c == " " ? col + 1 : col + 4 - col % 4
  return col + 0
}
function note_structure(line,    marker) {
  INDENT[NR] = indent_of(line)
  if (fence != "") {
    UNIT[NR] = unit
    marker = line; gsub(/[ \t\r]/, "", marker)
    if (index(marker, fence) == 1 && marker ~ /^(`+|~+)$/) { fence = ""; alone = 1 }
    return 0
  }
  if (line ~ /^[ \t]*([-*+]|[0-9]+[.)])[ \t]/) KIND[NR] = "item"
  else if (line ~ /^[ \t]*#+[ \t]/) { KIND[NR] = "heading"; match(line, /#+/); LEVEL[NR] = RLENGTH }
  else if (line ~ DELIMITERS && line ~ /\|/ && TEXT[NR - 1] ~ /\|/ && KIND[NR - 1] ~ /^(text)?$/) {
    KIND[NR] = KIND[NR - 1] = "row"; UNIT[NR - 1] = NR - 1
  }
  else if (line ~ /^[ \t]*\|/ || in_table) KIND[NR] = "row"
  else if (alone) KIND[NR] = line ~ FENCE ? "fence" : "text"
  alone = KIND[NR] == "heading"; in_table = KIND[NR] == "row"
  if (KIND[NR] != "") unit = NR
  UNIT[NR] = unit
  if (line ~ FENCE) { match(line, /(`+|~+)/); fence = substr(line, RSTART, RLENGTH) }
  else if (KIND[unit] == "text" && unit != NR && line ~ /^ ? ? ?(=+|-+)[ \t\r]*$/) {
    KIND[unit] = "heading"; LEVEL[unit] = line ~ /=/ ? 1 : 2; alone = 1
  }
  return KIND[NR] != ""
}
function owner(l,    i) {
  l = UNIT[l]
  if (KIND[l] ~ /^(text|fence)$/ && INDENT[l]) for (i = l - 1; i > 0; i--)
    if (KIND[i] == "item" && INDENT[i] < INDENT[l] && last_line(i) >= l) return i
  return l
}
function ends(i, at, kind) {
  if (kind == "heading") return KIND[i] == "heading" && LEVEL[i] <= LEVEL[at]
  return KIND[i] != "" && (INDENT[i] < INDENT[at] || INDENT[i] == INDENT[at] && KIND[i] != kind)
}
function last_line(at,    i, last, introduced) {
  for (i = last = at; i <= NR && (!KIND[i] || i == at); i++) if (UNIT[i]) last = i
  if (KIND[at] ~ /^(row|fence)$/) return last
  if (KIND[at] == "text") {
    for (introduced = last + 1; introduced <= NR && !UNIT[introduced]; introduced++) ;
    if (TEXT[last] !~ /:[*_ \t\r]*$/ || introduced > NR || KIND[introduced] == "heading") return last
    if (KIND[introduced] !~ /^(item|row)$/) return last_line(introduced)
    for (i = introduced; i <= NR && !ends(i, introduced, KIND[introduced]); i++) if (UNIT[i]) last = i
    return last
  }
  for (i = last + 1; i <= NR && !ends(i, at, KIND[at] == "heading" ? "heading" : "nested"); i++) if (UNIT[i]) last = i
  return last
}
function flush(    i) {
  if (nb) {
    for (i = 1; i <= nb; i++) { tokens(B0[i], N[i]); tokens(B1[i], N[i]) }
    spans(B0, S0); spans(B1, S1)
  }
  nb = 0; code_run = 0
}
function without_globs(s,    out, text, run) {
  out = text = ""
  while (match(s, /`+/)) {
    text = text substr(s, 1, RSTART - 1); run = substr(s, RSTART, RLENGTH)
    s = substr(s, RSTART + RLENGTH)
    if (code_run && length(run) != code_run) { text = text run; continue }
    if (code_run && text ~ /^ ?[^ \t]+ ?$/) gsub(/\*/, "x", text)
    out = out text run; text = ""
    code_run = code_run ? 0 : length(run)
  }
  return out text s
}
BEGIN {
  FENCE = "^[ \t]*(([-*+]|[0-9]+[.)])[ \t]+)*(```+[^`]*|~~~.*)$"
  DELIMITERS = "^[ \t]*[|]?[ \t]*:?-+:?[ \t]*([|][ \t]*:?-+:?[ \t]*)*[|]?[ \t\r]*$"
  alone = 1
  for (i = 0; i < 256; i++) HEX[sprintf("%02x", i)] = i
}
{
  line = $0
  gsub(/\037/, " ", line)
  gsub(/<[A-Za-z0-9_-]+>/, "x", line)
  if (line ~ /^[ \t\r]*$/) { flush(); in_table = 0; alone = fence == ""; if (fence != "") UNIT[NR] = unit; next }
  TEXT[NR] = line
  if (note_structure(line)) code_run = 0
  line = without_globs(line)
  N[++nb] = NR; B0[nb] = B1[nb] = line
  gsub(INVISIBLE, "", B0[nb]); gsub(INVISIBLE, " ", B1[nb])
}
END {
  flush()
  for (c = 1; c <= cited; c++) {
    at = owner(CITED[c])
    print CITED[c] "\037" CITE[c] "\037" at "\037" last_line(at)
  }
}
