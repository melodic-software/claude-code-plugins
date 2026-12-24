function esc(s) {
  gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s)
  return s
}
function flush(  i, rel, out) {
  if (key == "") return
  rel = (owner != "" && curowner == owner) ? "internal" : "external"
  out = "{\"from\":\"" esc(from) "\",\"to\":\"" esc(curto) "\","
  out = out "\"type\":\"" esc(curtype) "\",\"relation\":\"" rel "\","
  out = out "\"count\":" count ",\"files\":["
  for (i = 1; i <= nfiles && i <= cap; i++) {
    if (i > 1) out = out ","
    out = out "\"" esc(files[i]) "\""
  }
  out = out "]}"
  print out
}
{
  k = $2 SUBSEP $1
  if (k != key) {
    flush()
    key = k; curtype = $1; curto = $2
    split(curto, parts, "/"); curowner = parts[1]
    count = 0; nfiles = 0; delete files; delete seen
  }
  count++
  if (!($3 in seen)) { seen[$3] = 1; files[++nfiles] = $3 }
}
END { flush() }
