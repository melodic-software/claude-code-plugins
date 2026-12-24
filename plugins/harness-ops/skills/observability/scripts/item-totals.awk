function label(s) { return s == "" ? "(no item)" : s }
$1 == "item" {
  n++; row[n] = $0
  it = label($2)
  if (!(it in seen)) { seen[it] = 1; ni++; order[ni] = it }
  sessions[it] += $4; turns[it] += $5
  for (i = 6; i <= 9; i++) tok[it, i] += $i
  if ($3 != "") cloud[it]++
}
