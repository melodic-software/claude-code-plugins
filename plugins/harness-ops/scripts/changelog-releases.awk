function vcmp(a, b,   A, B, i) {
  split(a, A, "."); split(b, B, ".")
  for (i = 1; i <= 3; i++) {
    if (A[i] + 0 < B[i] + 0) return -1
    if (A[i] + 0 > B[i] + 0) return 1
  }
  return 0
}
function open_release(ver) {
  v = ver
  keep = lo != "" && vcmp(v, lo) >= 0 && vcmp(v, hi) <= 0
  if (lo == "") print "release\t" v
}
{ sub(/\r$/, "") }
/<Update label="[0-9]+\.[0-9]+\.[0-9]+"/ {
  match($0, /label="[0-9]+\.[0-9]+\.[0-9]+"/)
  open_release(substr($0, RSTART + 7, RLENGTH - 8))
  if (keep) print
  next
}
/^(\*\*[0-9]+\.[0-9]+\.[0-9]+\*\*|## [0-9]+\.[0-9]+\.[0-9]+)[[:space:]]*$/ {
  ver = $0
  gsub(/[*#[:space:]]/, "", ver)
  open_release(ver)
  if (keep) print
  next
}
/^[[:space:]]*<\/Update>/ {
  if (keep) print
  v = ""; keep = 0
  next
}
v == "" { next }
keep { print; next }
lo == "" && /^[[:space:]]*[*-][[:space:]]+/ {
  text = $0
  sub(/^[[:space:]]*[*-][[:space:]]+/, "", text)
  print "item\t" v "\t" text
}
