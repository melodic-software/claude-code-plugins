function cited(num, lower) {
  return lower ~ ("[a-z0-9_.-]+/[a-z0-9_.-]+#" num "([^0-9]|$)") ||
    lower ~ ("/(issues|pull)/" num "([^0-9]|$)")
}
function own_ref(s, lower,   m) {
  while (match(s, /(^|[^A-Za-z0-9_\/.&#-])#[0-9]+([^A-Za-z0-9_-]|$)/)) {
    m = substr(s, RSTART, RLENGTH)
    gsub(/[^0-9]/, "", m)
    if (!cited(m, lower)) return 1
    s = substr(s, RSTART + RLENGTH)
  }
  return 0
}
function flush(   i, s, lower) {
  if (n == 0) return
  lower = tolower(blk)
  if (!(lower ~ /as of[^0-9]*[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/ && lower ~ /recheck/)) {
    for (i = 1; i <= n; i++) {
      s = txt[i]
      gsub(/`[^`]*`/, "", s)
      gsub(/\]\([^)]*\)/, "]", s)
      gsub(/<[^>]*>/, "", s)
      gsub(/https?:\/\/[^[:space:]]*/, "", s)
      if (own_ref(s, lower)) print num[i]
    }
  }
  n = 0
  blk = ""
}
NR == 1 && /^---[[:space:]]*$/ { infm = 1; next }
infm { if (/^---[[:space:]]*$/) infm = 0; next }
fence_line() { flush(); next }
fence { next }
/^[[:space:]]*$/ { flush(); next }
{ n++; txt[n] = $0; num[n] = NR; blk = blk " " $0 }
END { flush() }
