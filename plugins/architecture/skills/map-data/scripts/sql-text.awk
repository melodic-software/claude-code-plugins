function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
function stripq(s) {
  gsub(/^[ \t]+|[ \t]+$/, "", s)
  if (substr(s, 1, 1) == "\"") { sub(/^"/, "", s); sub(/"$/, "", s) }
  if (substr(s, 1, 1) == "`") { sub(/^`/, "", s); sub(/`$/, "", s) }
  if (substr(s, 1, 1) == "[") { sub(/^\[/, "", s); sub(/\]$/, "", s) }
  return s
}
function jesc(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
function joined_cols(s,    n, k, parts, out) {
  gsub(/[[:space:]]/, "", s)
  n = split(s, parts, ",")
  out = ""
  for (k = 1; k <= n; k++) out = out (k > 1 ? "," : "") stripq(parts[k])
  return out
}
function has_col(list, col) { return index("," list ",", "," col ",") > 0 }
function con_name(s,    t) {
  if (!match(s, /^([Aa][Dd][Dd][ \t]+)?[Cc][Oo][Nn][Ss][Tt][Rr][Aa][Ii][Nn][Tt][ \t]+[^ \t]+/)) return ""
  t = substr(s, RSTART, RLENGTH)
  sub(/^.*[ \t]/, "", t)
  return stripq(t)
}
function close_pos(s,    i, c, depth, instr) {
  depth = 1; instr = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (instr != "") { if (c == instr) instr = "" }
    else if (c == "'" || c == "\"" || c == "`") instr = c
    else if (c == "(") depth++
    else if (c == ")") { depth--; if (depth == 0) return i }
  }
  return 0
}
function split_actions(s,    n, i, c, depth, instr, cur_a) {
  n = 0; depth = 0; instr = ""; cur_a = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (instr != "") { if (c == instr) instr = "" }
    else if (c == "'" || c == "\"" || c == "`") instr = c
    else if (c == "(") depth++
    else if (c == ")") depth--
    else if (c == "," && depth == 0) { acts[++n] = cur_a; cur_a = ""; continue }
    cur_a = cur_a c
  }
  acts[++n] = cur_a
  return n
}
