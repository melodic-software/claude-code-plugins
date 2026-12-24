function flush(   rest, n, lead, t) {
  if (b == "") return
  n = 0; rest = b; lead = ""; split("", seen)
  while (match(rest, tok)) {
    t = substr(rest, RSTART, RLENGTH)
    if (n == 0 && !(t in seen)) lead = substr(rest, 1, RSTART - 1)
    if (!(t in seen)) { seen[t] = 1; n++ }
    rest = substr(rest, RSTART + RLENGTH)
  }
  if (n == 0) notoken++
  else {
    if (n > 1) multi++
    sub(/^- /, "", lead)
    if (lead !~ /[[:alnum:]][^:]*:[[:space:]]/) nolead++
  }
  if (tolower(b) ~ /unsure/ && b ~ /\/session-flow:workflow/) filler++
  b = ""
}
/^- / { flush(); b = $0; next }
/^[[:space:]]+[^[:space:]]/ { if (b != "") b = b " " $0; next }
{ flush() }
END { flush(); print notoken + 0, multi + 0, nolead + 0, filler + 0 }
