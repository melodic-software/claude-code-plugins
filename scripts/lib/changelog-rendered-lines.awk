{
  if (!infence && inhtml) {
    p = index($0, "-->")
    if (p == 0) next
    inhtml = 0
    rem = substr($0, p + 3)
    while ((q = index(rem, "<!--")) > 0) {
      rem = substr(rem, q + 4)
      r = index(rem, "-->")
      if (r == 0) { inhtml = 1; break }
      rem = substr(rem, r + 3)
    }
    next
  }
  # Not {0,3}: a mawk build can lack interval expressions (https://invisible-island.net/mawk/manpage/mawk.html).
  if (match($0, /^ ? ? ?`+/) || match($0, /^ ? ? ?~+/)) {
    seg = substr($0, RSTART, RLENGTH)
    sub(/^ +/, "", seg)
    mchar = substr(seg, 1, 1)
    mlen = length(seg)
    rest = substr($0, RSTART + RLENGTH)
    if (mlen >= 3) {
      if (!infence) {
        if (!(mchar == "`" && rest ~ /`/)) { infence = 1; fchar = mchar; flen = mlen; if (keep != "") print "\001" $0; next }
      } else if (mchar == fchar && mlen >= flen && rest ~ /^[ \t]*$/) {
        infence = 0; if (keep != "") print "\001" $0; next
      }
    }
  }
  if (infence) { if (keep != "") print "\001" $0; next }
  print
  rem = $0
  while ((q = index(rem, "<!--")) > 0) {
    rem = substr(rem, q + 4)
    r = index(rem, "-->")
    if (r == 0) { inhtml = 1; break }
    rem = substr(rem, r + 3)
  }
}
