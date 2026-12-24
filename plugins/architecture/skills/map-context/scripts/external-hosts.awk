function norm(s) {
  gsub(/\[[0-9]+\]/, "", s)
  gsub(/[^a-z0-9]/, "", s)
  return s
}
function http_signal(key,    n, seg, leaf, parent) {
  gsub(/__/, ".", key)
  n = split(tolower(key), seg, ".")
  leaf = norm(seg[n])
  parent = (n > 1 ? norm(seg[n - 1]) : "")
  if (parent ~ /^(license|contact|servers|externaldocs|bugs|repository|homepage)$/) return 0
  if (leaf ~ /^(homepage|repository|repo|bugs|license|site|docs|documentation)(url|uri)$/) return 0
  return leaf ~ /(url|uri|endpoint|host|hostname|address|authority|server)s?$/
}
$1 != "" && $2 != "" && $4 != "" {
  kind = $1
  host = $2
  port = $3
  key = $4
  if (kind !~ /^(http|sql|storage|broker|authority|cache|mail)$/) next
  if (kind == "http" && !http_signal(key)) next
  if (host ~ /[^a-z0-9.-]/ || index(host, ".") == 0 || index(host, "..") > 0) next
  if (port != "" && port !~ /^[0-9]+$/) next
  printf "%s\034%s\034%s\034%s\034%s\n", kind, host, port, rel, key
}
