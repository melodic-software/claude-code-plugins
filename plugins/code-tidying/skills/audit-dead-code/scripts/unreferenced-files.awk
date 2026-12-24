NR == FNR {
  key = $1
  path = $2
  if (key == "" || path == "") next
  owners[key, ++nowners[key]] = path
  want[path] = 1
  next
}
{
  line = $0
  sub(/\r$/, "", line)
  best = ""
  n = length(line)
  for (i = 1; i <= n; i++) {
    if (substr(line, i, 1) != ":") continue
    cand = substr(line, i + 1)
    if ((cand in nowners) && length(cand) > length(best)) best = cand
  }
  if (best == "") next
  file = substr(line, 1, length(line) - length(best) - 1)
  sub(/^\.\//, "", file)
  for (j = 1; j <= nowners[best]; j++) {
    path = owners[best, j]
    if (path != file) saved[path] = 1
  }
}
END {
  for (path in want) if (!(path in saved)) print path
}
