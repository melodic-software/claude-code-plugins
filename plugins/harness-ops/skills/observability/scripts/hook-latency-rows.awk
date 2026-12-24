BEGIN { load_budgets() }
NR == 1 {
  if ($3 == "") {
    printf "EMPTY\t%s\n", $1
    exit
  }
  printf "META\t%s\t%s\n", $1, $2
}
{
  b = ($4 in budget) ? budget[$4] : ""
  reason = flag_reason(b)
  printf "ROW\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", $3, $4, $5, $6, $7, $8, (b == "" ? "-" : b), $9, ($10 == "" ? "-" : $10), $11, (reason == "" ? "-" : reason)
}
