# GENERATED from lib/org-standards-index.awk by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
{ gsub(/\r/, "") }
function cells(s,    n, i) {
  if (s !~ /^\|.*\|[ \t]*$/ || index(s, "\\|") || index(s, "\037")) return 0
  n = split(s, C, "|")
  if (n != 5 || C[5] !~ /^[ \t]*$/) return 0
  for (i = 2; i <= 4; i++) gsub(/^[ \t]+|[ \t]+$/, "", C[i])
  return 1
}
index($0, "|") == 0 { state = 0; next }
!cells($0) { print NR "\037junk"; next }
state == 0 {
  if (tolower(C[2]) == "surface" && tolower(C[3]) == "applies when" && tolower(C[4]) == "file") { state = 1; print NR "\037head" }
  else print NR "\037junk"
  next
}
state == 1 {
  if (C[2] ~ /^:?-+:?$/ && C[3] ~ /^:?-+:?$/ && C[4] ~ /^:?-+:?$/) { state = 2; print NR "\037head" }
  else { state = 0; print NR "\037junk" }
  next
}
{
  f = C[4]
  if (f ~ /^`[^`]+`$/) f = substr(f, 2, length(f) - 2)
  gsub(/^[ \t]+|[ \t]+$/, "", f)
  print NR "\037row\037" C[2] "\037" C[3] "\037" f
}
