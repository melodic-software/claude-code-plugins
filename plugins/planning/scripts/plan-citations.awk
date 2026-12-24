function shape_row(info,   words, n, hash, path, symbol, line, form) {
  sub(/^[ \t]*shape/, "", info)
  sub(/^[ \t]+/, "", info)
  sub(/[ \t]+$/, "", info)
  gsub(/[ \t]+/, " ", info)
  n = split(info, words, / /)
  form = "ok"
  path = symbol = line = ""
  if (info ~ /[\001-\037\177]/) {
    form = "malformed"
    gsub(/[\001-\037\177]/, "?", info)
  } else if (n < 1 || n > 2) form = "malformed"
  else {
    hash = index(words[1], "#")
    path = hash ? substr(words[1], 1, hash - 1) : words[1]
    symbol = hash ? substr(words[1], hash + 1) : ""
    sub(/^(\.\/)+/, "", path)
    sub(/\/+$/, "", path)
    if (path == "" || (hash && symbol == "")) form = "malformed"
    if (n == 2) {
      if (words[2] ~ /^L[1-9][0-9]*$/) line = substr(words[2], 2)
      else form = "malformed"
    }
  }
  printf "S\037%d\037%s\037%s\037%s\037%s\037%s\n", NR, form, path, symbol, line, info
}
{ sub(/\r$/, "") }
quoted_fence($0) {
  if (fence_opened && fence_info ~ /^[ \t]*shape([ \t]|$)/) shape_row(fence_info)
  next
}
in_fence { next }
/<!-- citation-example -->/ { next }
{
  line = $0
  offset = 0
  while (match(line, /[A-Za-z0-9_.\/+-]+:[0-9]+(-[0-9]+)?(,[0-9]+(-[0-9]+)?)*/)) {
    start = RSTART
    len = RLENGTH
    token = substr(line, start, len)
    before = (offset + start > 1) ? substr($0, offset + start - 1, 1) : ""
    rest = substr(line, start + len)
    line = rest
    offset += start + len - 1
    if (before ~ /[]A-Za-z0-9_.\/+:~@$)}-]/) continue
    if (rest ~ /^[A-Za-z0-9_.:\/-]*[A-Za-z0-9_]/) continue
    path = token
    sub(/:[0-9,-]+$/, "", path)
    spec = substr(token, length(path) + 2)
    sub(/^(\.\/)+/, "", path)
    if (path !~ /[A-Za-z]/ || path !~ /[\/.]/) continue
    n = split(spec, items, ",")
    for (i = 1; i <= n; i++) {
      first = items[i]
      last = items[i]
      if (index(first, "-")) { sub(/-.*/, "", first); sub(/^[0-9]+-/, "", last) }
      printf "C\t%d\t%s\t%s\t%s\n", NR, path, first, last
    }
  }
}
END { if (in_fence) exit 4 }
