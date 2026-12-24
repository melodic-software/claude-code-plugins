function cited(n) {
  return blk ~ ("[a-z0-9_.-]+/[a-z0-9_.-]+#" n "([^0-9]|$)") ||
    blk ~ ("/(issues|pull)/" n "([^0-9]|$)")
}
function own_ref(s,   m) {
  while (match(s, ref)) {
    m = substr(s, RSTART, RLENGTH)
    gsub(/[^0-9]/, "", m)
    if (!cited(m)) return 1
    s = substr(s, RSTART + RLENGTH)
  }
  return 0
}
function flush(   k) {
  if (nb > 0 && !(blk ~ asof && blk ~ recheck))
    for (k = 1; k <= nb; k++) if (own_ref(hl[k])) printf "%s\003%s:\n", cur, hit[k]
  nb = 0; blk = ""
}
function strip_spans(s,   out, run, rest, k) {
  out = ""
  while (match(s, /`+/)) {
    run = substr(s, RSTART, RLENGTH)
    out = out substr(s, 1, RSTART - 1)
    rest = substr(s, RSTART + RLENGTH)
    k = index(rest, run)
    if (k == 0) { out = out run; s = rest; continue }
    s = substr(rest, k + length(run))
  }
  return out s
}
FNR == 1 { flush(); cur = FILENAME; infence = 0; incode = 0; inlist = 0; prevblank = 1 }
{
  text = $0
  sub(/\r$/, "", text)
  if (match(text, /^ ? ? ?(````*|~~~~*)/) && (infence || text ~ /^ *~/ || substr(text, RLENGTH + 1) !~ /`/)) {
    flush()
    incode = 0; prevblank = 0
    d = substr(text, RSTART, RLENGTH); gsub(/ /, "", d)
    if (!infence) { infence = 1; fence = d } else if (index(d, fence) == 1 && substr(text, RSTART + RLENGTH) ~ /^[ \t]*$/) infence = 0
    next
  }
  if (infence) next
  if (text ~ /^[ \t]*$/) { flush(); prevblank = 1; next }
  if (text ~ /^(    |\t)/) {
    if (incode || (prevblank && !inlist)) { incode = 1; prevblank = 0; next }
  } else {
    incode = 0
    if (text ~ /^ ? ? ?([-*+]|[0-9]+[.)])[ \t]/) inlist = 1
    else if (prevblank) inlist = 0
  }
  prevblank = 0
  low = tolower(text)
  blk = blk " " low
  low = strip_spans(low)
  gsub(/todo\(#[0-9]+\)/, "", low)
  if (low ~ ref) { hit[++nb] = FNR; hl[nb] = low }
}
END { flush() }
