function pathlike(t) { return t ~ /^(\.\.?(\/|$)|\/)/ }
function local_path(t, decl) {
  sub(/#.*$/, "", t)
  sub(/\[[^]]*\]$/, "", t)
  path(trim(t), decl, "")
}
{
  line = $0
  sub(/\r$/, "", line)
  while (line ~ /\\$/) {
    sub(/\\$/, "", line)
    if ((getline more) > 0) { sub(/\r$/, "", more); line = line more } else break
  }
  sub(/(^|[[:space:]])#.*$/, "", line)
  gsub(/[[:space:]]+--hash=[^[:space:]]+/, "", line)
  line = trim(line)
  if (line == "") next
  if (match(line, /^(-r|--requirement)[[:space:]=]*/)) {
    t = substr(line, RLENGTH + 1)
    if (t == "") unread(line)
    else printf "include\t%s\t%s\n", t, tidy(line)
  } else if (match(line, /^(-e|--editable)[[:space:]=]*/)) {
    t = substr(line, RLENGTH + 1)
    if (t ~ /:\/\//) {
      if (match(t, /#egg=[A-Za-z0-9._-]+/)) pkg(substr(t, RSTART + 5, RLENGTH - 5), line)
      else unread(line)
    } else {
      sub(/^file:/, "", t)
      if (pathlike(t)) local_path(t, line)
      else unread(line)
    }
  } else if (line ~ /^-(i|f|c)([[:space:]=]|$)|^--(index-url|extra-index-url|find-links|trusted-host|no-index|pre|prefer-binary|no-binary|only-binary|require-hashes|use-feature|constraint)([[:space:]=]|$)/) next
  else if (line ~ /^-/) unread(line)
  else if (pathlike(line)) local_path(line, line)
  else pep508(line, line)
}
