function emit(f, n, key, msg) { printf "%s\t%d\t%s\t%s\n", f, n, (key == "" ? "-" : key), msg }
function guarded_tool(l, tok) {
  if (!match(l, /command -v[[:space:]]+[^[:space:];|&)]+/)) return ""
  tok = substr(l, RSTART, RLENGTH)
  sub(/^command -v[[:space:]]+/, "", tok)
  gsub(/["\047]/, "", tok)
  return tok
}
