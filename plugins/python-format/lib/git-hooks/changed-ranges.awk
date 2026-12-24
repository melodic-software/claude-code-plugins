# GENERATED from lib/git-hooks/changed-ranges.awk by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
function bare(s) { s = substr(s, 2); sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
function flush(i, k, lo, hi) {
  for (i = 1; i <= na; i++) {
    k = key[i]
    if (gone[k] > 0) { gone[k]--; continue }
    if (lo && at[i] == hi + 1) { hi++; continue }
    if (lo) printf "%s\t%d\t%d\n", path, lo, hi
    lo = at[i]; hi = lo
  }
  if (lo) printf "%s\t%d\t%d\n", path, lo, hi
  na = 0; split("", gone)
}
left > 0 || right > 0 {
  c = substr($0, 1, 1)
  if (c == " ") { left--; right--; line++; next }
  if (c == "-") { left--; if (skip) gone[bare($0)]++; next }
  if (c == "+") { right--; if (path != "") { na++; at[na] = line; key[na] = bare($0) } line++; next }
  if (c == "\\") next
}
/^\+\+\+ / { flush(); path = substr($0, 5); sub(/\t$/, "", path); if (path ~ /^b\//) path = substr(path, 3); else path = ""; next }
/^@@ / {
  split($2, o, ",")
  left = (o[2] == "") ? 1 : o[2] + 0
  split($3, n, ",")
  line = substr(n[1], 2) + 0
  right = (n[2] == "") ? 1 : n[2] + 0
}
END { flush() }
