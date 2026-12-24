{ sub(/\r$/, "") }
NR == want {
  path = ""
  for (i = 1; i <= 6; i++) if (i in stack) path = path (path == "" ? "" : "\037") stack[i]
  print $0
  print (infence ? 1 : 0)
  print path
  found = 1
  exit
}
NR == 1 && /^---[[:space:]]*$/ { infm = 1; next }
infm { if (/^---[[:space:]]*$/) infm = 0; next }
incomment { if (/-->/) incomment = 0; next }
!infence && /^[ \t]*<!--/ && !/-->/ { incomment = 1; next }
match($0, /^[ \t]*(````*|~~~~*)/) && (infence || /^[ \t]*~/ || substr($0, RLENGTH + 1) !~ /`/) {
  run = substr($0, 1, RLENGTH)
  gsub(/[ \t]/, "", run)
  if (!infence) { infence = 1; fence = run }
  else if (index(run, fence) == 1 && substr($0, RLENGTH + 1) ~ /^[ \t]*$/) infence = 0
  next
}
!infence && /^#{1,6}[ \t]/ {
  level = match($0, /[^#]/) - 1
  for (i = level; i <= 6; i++) delete stack[i]
  h = $0
  sub(/[ \t]+$/, "", h)
  stack[level] = h
}
