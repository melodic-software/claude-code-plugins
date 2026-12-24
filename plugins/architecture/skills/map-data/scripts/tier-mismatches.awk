function jesc(s) {
  gsub(/\\/, "\\\\", s)
  gsub(/"/, "\\\"", s)
  return s
}
function note(kind, row) {
  printf "{\"kind\":\"%s\",\"detail\":\"%s\",\"evidence\":\"%s\"}\n", kind, jesc(detail), jesc(field(line[row], "evidence")) >> mismatches
}
BEGIN { n = 0 }
{
  n++
  line[n] = $0
  tool[n] = field($0, "tool")
  from[n] = field($0, "from")
  to[n] = field($0, "to")
  cols[n] = field($0, "columns")
  card[n] = field($0, "cardinality")
  opt[n] = field($0, "optional")
  key[n] = from[n] SUBSEP to[n] SUBSEP cols[n]
}
END {
  for (i = 1; i <= n; i++) if (tool[i] == winner) win[key[i]] = i
  for (i = 1; i <= n; i++) if (tool[i] != winner) other[key[i]] = i
  for (k in win) {
    if (!(k in other)) {
      i = win[k]
      detail = from[i] "." cols[i] " -> " to[i] " is declared by " winner " and absent from the other shipped tier"
      note("missing-in-other", i)
    } else {
      j = other[k]
      i = win[k]
      if (card[i] != card[j]) {
        detail = from[i] "." cols[i] " cardinality " card[i] " in " winner " and " card[j] " in " tool[j]
        note("cardinality", i)
      }
      if (opt[i] != opt[j]) {
        detail = from[i] "." cols[i] " optionality " opt[i] " in " winner " and " opt[j] " in " tool[j]
        note("optionality", i)
      }
    }
  }
  for (k in other) {
    if (!(k in win)) {
      j = other[k]
      detail = from[j] "." cols[j] " -> " to[j] " is declared by " tool[j] " and absent from " winner
      note("missing-in-winner", j)
    }
  }
}
