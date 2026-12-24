$1 == "temporality" { bad = bad (bad ? "; " : "") $2 " aggregationTemporality=" $3 }
$1 == "ambiguous" { na++; amb_list[na] = $2 }
END {
  if (bad != "") {
    printf "TEMPORALITY\t%s\n", bad
    exit
  }
  if (n == 0) {
    printf "EMPTY\n"
    exit
  }
  for (k = 1; k <= ni; k++) {
    it = order[k]
    total = tok[it, 6] + tok[it, 7] + tok[it, 8] + tok[it, 9]
    printf "ITEM\t%s\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d\n", it, sessions[it], cloud[it] + 0, turns[it], tok[it, 6], tok[it, 7], tok[it, 8], tok[it, 9], total
  }
  for (r = 1; r <= n; r++) {
    split(row[r], f, "\t")
    if (f[3] != "") printf "CLOUD\t%s\t%s\t%d\t%d\t%d\t%d\t%d\n", label(f[2]), f[3], f[5], f[6], f[7], f[8], f[9]
  }
  for (a = 1; a <= na; a++) printf "AMBIGUOUS\t%s\n", amb_list[a]
}
