function arraylist(v, sep,   inner, parts, n, i, out) {
  gsub(/^\[|\]$/, "", v)
  if (v == "") return ""
  n = split(v, parts, "\",\"")
  out = ""
  for (i = 1; i <= n; i++) {
    inner = parts[i]
    gsub(/^"|"$/, "", inner)
    out = out (i > 1 ? sep : "") inner
  }
  return out
}
function arraycount(v,   parts) {
  gsub(/^\[|\]$/, "", v)
  if (v == "") return 0
  return split(v, parts, "\",\"")
}
