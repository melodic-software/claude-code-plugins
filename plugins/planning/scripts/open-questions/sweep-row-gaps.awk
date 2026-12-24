NF < 3 { next }
{
  m = $2 + 0; n = substr($3, 2) + 0; seen[m " " n] = 1
  if (!(m in lo) || n < lo[m]) lo[m] = n
  if (n > hi[m]) hi[m] = n
  if (m > top) top = m
}
END {
  prev = 0
  for (m = 1; m <= top; m++) {
    if (!(m in lo)) continue
    if (lo[m] != 1 && lo[m] != prev + 1) print "sweep " m " starts at S" lo[m] ", not S1" (prev ? " or S" prev + 1 : "")
    for (n = lo[m]; n <= hi[m]; n++) if (!((m " " n) in seen)) print "sweep " m " has no row for S" n
    prev = hi[m]
  }
}
