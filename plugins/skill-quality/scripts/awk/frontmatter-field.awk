$0 ~ "^" k ":[[:space:]]*" {
  val = $0
  sub("^" k ":[[:space:]]*", "", val)
  if (val ~ /^[|>]([0-9][+-]?|[+-][0-9]?)?[[:space:]]*(#.*)?$/) {
    fold = (val ~ /^>/)
    out = ""; started = 0
    while ((getline line) > 0) {
      if (line ~ /^[[:space:]]*$/) { if (started) out = out (fold ? " " : "\n"); continue }
      if (line !~ /^[[:space:]]/) break
      sub(/^[[:space:]]+/, "", line)
      if (started) out = out (fold ? " " : "\n")
      out = out line
      started = 1
    }
    print out
    exit
  }
  print fm_strip_comment(val)
  exit
}
