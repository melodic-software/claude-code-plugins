{ sub(/\r$/, "") }
/^[[:space:]]*\[/ && !grab {
  sec = $0; sub(/^[[:space:]]*\[/, "", sec); sub(/\].*$/, "", sec)
  insec = (sec == "dependency-groups"); next
}
!insec { next }
{
  line = $0
  sub(/#.*$/, "", line)
  if (!grab) {
    if (line !~ /=/) next
    sub(/^[^=]*=/, "", line)
    depth = 0
    grab = 1
  }
  buf = buf line
  depth += gsub(/\[/, "[", line) - gsub(/\]/, "]", line)
  if (depth <= 0) grab = 0
}
END {
  gsub(/\{[^}]*\}/, "", buf)
  while (match(buf, /"[^"]*"/)) {
    s = substr(buf, RSTART + 1, RLENGTH - 2)
    sub(/[[<>=!~;[].*$/, "", s)
    gsub(/[[:space:]]/, "", s)
    if (s != "") print s
    buf = substr(buf, RSTART + RLENGTH)
  }
}
