function judged(i, k) {
  if (whole) return 1
  for (k = 1; k <= n; k++) if (i >= s[k] && i <= e[k]) return 1
  return 0
}
function locate(cmd, needle, i) {
  if (needle == "") return first
  for (i = 1; i <= lines; i++)
    if (index(src[i], needle) && (cmd == "" || index(src[i], cmd)) && judged(i)) return i
  return first
}
function row(at, msg, k) {
  if (k == "advisory") printf "%s:%s: %s\n", want, at, msg >> adv
  else printf "%s:%s: %s\n", want, at, msg
}
BEGIN {
  want = ENVIRON["REPORT_PATH"]
  kind = "blocking"
  while ((getline l < ranges) > 0) { split(l, r, "\t"); if (r[1] == want) { n++; s[n] = r[2] + 0; e[n] = r[3] + 0 } }
  while ((getline l < file) > 0) src[++lines] = l
}
/^[ \t]*$/ { next }
!/^  / {
  if (head != "") row(first, head, kind)
  if (/^stale-path-verify: /) kind = "advisory"
  else if (/^[a-z-]+-verify: /) kind = "blocking"
  head = $0; at = first; next
}
{
  d = substr($0, 3)
  if (d !~ /^\.\.\. and /) {
    cmd = ""; needle = d
    if ((p = index(d, " (not in ")) > 0) {
      needle = substr(d, 1, p - 1); cmd = needle
      sub(/ .*/, "", cmd); sub(/.* /, "", needle)
    } else if ((p = index(d, " (")) > 0) needle = substr(d, 1, p - 1)
    at = locate(cmd, needle)
  }
  if (head != "") { row(at, head, kind); head = "" }
  row(at, $0, kind)
}
END { if (head != "") row(first, head, kind) }
