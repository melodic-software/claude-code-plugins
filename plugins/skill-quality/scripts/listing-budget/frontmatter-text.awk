function trim_ws(v) {
  sub(/^[[:space:]]+/, "", v)
  sub(/[[:space:]]+$/, "", v)
  return v
}
function strip_quotes(s,   n, q) {
  n = length(s)
  if (n < 2) return s
  q = substr(s, 1, 1)
  if ((q == "\"" || q == "\047") && substr(s, n, 1) == q) return substr(s, 2, n - 2)
  return s
}
function normalize_bool(v) { return tolower(trim_ws(strip_quotes(trim_ws(v)))) }
function strip_trailing_nl(v) { sub(/\n+$/, "", v); return v }
function fm_field(k,   i, val, fold, acc, started, ln, j) {
  for (i = 1; i <= FN; i++) {
    if (FM[i] ~ "^" k ":[[:space:]]*") {
      val = FM[i]
      sub("^" k ":[[:space:]]*", "", val)
      if (val ~ /^[|>]([0-9][+-]?|[+-][0-9]?)?[[:space:]]*(#.*)?$/) {
        fold = (val ~ /^>/)
        acc = ""; started = 0
        for (j = i + 1; j <= FN; j++) {
          ln = FM[j]
          if (ln ~ /^[[:space:]]*$/) { if (started) acc = acc (fold ? " " : "\n"); continue }
          if (ln !~ /^[[:space:]]/) break
          sub(/^[[:space:]]+/, "", ln)
          if (started) acc = acc (fold ? " " : "\n")
          acc = acc ln
          started = 1
        }
        return acc
      }
      return fm_strip_comment(val)
    }
  }
  return ""
}
