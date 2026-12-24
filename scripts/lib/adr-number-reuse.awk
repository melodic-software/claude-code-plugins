function record(path) { return path ~ /^docs\/adr\/[0-9][0-9][0-9][0-9]-[^\/]+$/ }
function number(path) { return substr(path, 10, 4) }
function flush(  i, n) {
  for (i = 1; i <= removals; i++) { retired[number(removed[i])] = removed[i]; gone[removed[i]] = 1; delete live[removed[i]] }
  for (i = 1; i <= additions; i++) {
    n = number(added[i])
    live[added[i]] = 1
    if ((n in retired) && !(added[i] in gone)) reuse[added[i]] = retired[n]
  }
  removals = additions = 0
}
FILENAME == ARGV[1] { if ($0 != "") present[$0] = 1; next }
$1 == "commit" { flush(); next }
$1 == "A" && record($2) { added[++additions] = $2 }
$1 == "D" && record($2) { removed[++removals] = $2 }
$1 ~ /^R/ {
  if (record($2) && record($3) && number($2) == number($3)) {
    if ($2 in reuse) reuse[$3] = reuse[$2]
    delete live[$2]
    live[$3] = 1
    next
  }
  if (record($2)) removed[++removals] = $2
  if (record($3)) added[++additions] = $3
}
END {
  flush()
  for (path in present) {
    n = number(path)
    if (!(path in live) && !(path in gone) && (n in retired)) reuse[path] = retired[n]
    if (path in reuse) printf "%s: %s takes the number of the deleted %s\n", n, path, reuse[path]
  }
}
