function mask(t, re,   out, r) {
  out = ""
  while (match(t, re)) {
    r = substr(t, RSTART, RLENGTH)
    gsub(/./, "x", r)
    out = out substr(t, 1, RSTART - 1) r
    t = substr(t, RSTART + RLENGTH)
  }
  return out t
}
function spans(t,   out, r) {
  out = ""
  while (match(t, /`[^`]*`/)) {
    r = substr(t, RSTART, RLENGTH)
    if (r ~ /[$][{]user_config[.]/ || r ~ /^`(true|on|false)`$/) gsub(/`/, " ", r)
    else gsub(/./, "x", r)
    out = out substr(t, 1, RSTART - 1) r
    t = substr(t, RSTART + RLENGTH)
  }
  return out t
}
function judge(s, off,   low, rest, pos, tok, key, k, line) {
  low = tolower(s)
  if (low ~ /(unexpanded|unset).*means/ || (low ~ /substitut/ && low ~ /token|placeholder/)) return
  pos = 0
  rest = s
  while (match(rest, /[$][{]user_config[.][A-Za-z0-9_]+[}]/)) {
    tok = substr(rest, RSTART, RLENGTH)
    if (tolower(substr(s, 1, pos + RSTART - 1)) ~ /(^|[^a-z])(when|if|unless)[^a-z]/ &&
      tolower(substr(rest, RSTART + RLENGTH)) ~ /^[`)*_[:space:]]*is[[:space:]]+(true|on|false)([^a-z]|$)/) {
      key = tok
      sub(/^[$][{]user_config[.]/, "", key)
      sub(/[}]$/, "", key)
      line = lnum[1]
      for (k = 1; k <= nl; k++) if (lstart[k] <= off + pos + RSTART - 1) line = lnum[k]
      printf "%d\t%s\n", line, key
    }
    pos += RSTART + RLENGTH - 1
    rest = substr(rest, RSTART + RLENGTH)
  }
}
function flush(   t, i, start, c, nx) {
  if (nl == 0) return
  t = spans(para)
  t = mask(t, "[]][(][^)]*[)]")
  t = mask(t, "<[a-z]+:[^>]*>")
  t = mask(t, "https?:[^[:space:]]*")
  t = mask(t, "(e[.]g|i[.]e|[Ee]tc|vs|cf)[.]")
  start = 1
  for (i = 1; i <= length(t); i++) {
    c = substr(t, i, 1)
    nx = substr(t, i + 1, 1)
    if ((c == "." || c == "!" || c == "?") && (nx == "" || nx == " ")) {
      judge(substr(t, start, i - start + 1), start)
      start = i + 1
    }
  }
  if (start <= length(t)) judge(substr(t, start), start)
  para = ""
  nl = 0
}
NR == 1 && /^---[[:space:]]*$/ { infm = 1; next }
infm { if (/^---[[:space:]]*$/) infm = 0; next }
{
  fl = $0
  fd = 0
  while (match(fl, /^ ? ? ?> ?/)) { fd++; fl = substr(fl, RSTART + RLENGTH) }
}
fence && fd < fdepth { fence = 0 }
fence {
  if (match(fl, /^[[:space:]]*(`+|~+)[[:space:]]*$/)) {
    m = fl
    gsub(/[[:space:]]/, "", m)
    if (substr(m, 1, 1) == fch && length(m) >= flen) fence = 0
  }
  next
}
match(fl, /^[[:space:]]*(```+|~~~+)/) {
  m = substr(fl, RSTART, RLENGTH)
  gsub(/[[:space:]]/, "", m)
  flush()
  fence = 1
  fch = substr(m, 1, 1)
  flen = length(m)
  fdepth = fd
  next
}
/^[[:space:]]*$/ { flush(); next }
/^[[:space:]]*(#|[-*+][[:space:]]|[0-9]+[.)][[:space:]]|[|>])/ { flush() }
{
  if (nl > 0) para = para " "
  nl++
  lstart[nl] = length(para) + 1
  lnum[nl] = NR
  para = para $0
}
END { flush() }
