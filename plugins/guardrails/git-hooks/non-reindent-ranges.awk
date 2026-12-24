BEGIN { want = ENVIRON["GL_WANT"] }
function bare(s) { s = substr(s, 2); sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
function flush(i, lo, hi) {
  for (i = 1; i <= na; i++) {
    if (gone[key[i]] > 0) { gone[key[i]]--; continue }
    if (lo && at[i] == hi + 1) { hi++; continue }
    if (lo) print lo, hi
    lo = at[i]; hi = lo
  }
  if (lo) print lo, hi
  na = 0; split("", gone)
}
left > 0 || right > 0 {
  c = substr($0, 1, 1)
  if (c == " ") { left--; right--; line++; next }
  if (c == "-") { left--; gone[bare($0)]++; next }
  if (c == "+") { right--; if (match_file) { na++; at[na] = line; key[na] = bare($0) } line++; next }
  if (c == "\\") next
}
/^\+\+\+ / {
  flush()
  p = substr($0, 5); sub(/\t$/, "", p)
  match_file = (p == want)
  next
}
/^@@ / {
  split($2, o, ","); left = (o[2] == "") ? 1 : o[2] + 0
  split($3, n, ","); line = substr(n[1], 2) + 0; right = (n[2] == "") ? 1 : n[2] + 0
}
END { flush() }
