function push(line) {
  if (line ~ /^[[:space:]]*$/) return
  lines[++n] = line
}
{
  raw = $0
  if (raw ~ /^::error [^:]*::/ && (index(raw, "%0A") > 0 || index(raw, "%0D") > 0 || index(raw, "%25") > 0)) {
    gsub(/%0D/, "", raw)
    gsub(/%0A/, "\n", raw)
    gsub(/%25/, "%", raw)
    parts = split(raw, segs, "\n")
    for (i = 1; i <= parts; i++) push(segs[i])
  } else {
    push(raw)
  }
}
END {
  if (n == 0) exit
  start = n - max_lines + 1
  if (start < 1) start = 1
  used = 0
  keep_from = n + 1
  for (i = n; i >= start; i--) {
    add = length(lines[i]) + (keep_from <= n ? 1 : 0)
    if (used + add > max_chars) break
    used += add
    keep_from = i
  }
  if (keep_from > n) {
    printf "%s\n", substr(lines[n], 1, max_chars)
    exit
  }
  for (i = keep_from; i <= n; i++) print lines[i]
}
