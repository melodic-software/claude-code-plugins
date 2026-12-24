function scrub(s,   q) {
  q = sprintf("%c", 39)
  gsub(/"[^"]*"/, "", s)
  gsub(q "[^" q "]*" q, "", s)
  sub(/\/\/.*/, "", s)
  return s
}
function declares_class(s) {
  return (s ~ /^[[:space:]]*[A-Za-z]/ &&
          s ~ /(^|[[:space:]])class[[:space:]]+[A-Za-z_]/)
}
!seen && /class[[:space:]]+InvoiceTotal([^[:alnum:]_]|$)/ { seen = 1; decl = NR }
seen && !finished {
  if (!entered && NR > decl && declares_class($0)) { finished = 1; next }
  buf[++n] = $0
  code = scrub($0)
  opens = gsub(/\{/, "{", code)
  closes = gsub(/\}/, "}", code)
  depth += opens - closes
  if (opens > 0) entered = 1
  if (entered && depth <= 0) { finished = 1; closed = 1 }
}
END {
  if (!seen) exit
  if (!closed) n = 1
  for (i = 1; i <= n; i++) print buf[i]
}
