BEGIN { while ((got = (getline l < ids)) > 0) tag[l] = sprintf("%06d/", ++count); if (got < 0) exit 2 }
function bare(s) { s = substr(s, 2); sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
function flush(i, lo, hi, klo, khi) {
  for (i = 1; i <= na; i++) {
    if (lo && at[i] == hi + 1) hi++
    else { if (lo) printf "%s\t%d\t%d\n", path, lo, hi > all; lo = at[i]; hi = lo }
    if (gone[key[i]] > 0) { gone[key[i]]--; continue }
    if (klo && at[i] == khi + 1) { khi++; continue }
    if (klo) printf "%s\t%d\t%d\n", path, klo, khi > kept
    klo = at[i]; khi = klo
  }
  if (lo) printf "%s\t%d\t%d\n", path, lo, hi > all
  if (klo) printf "%s\t%d\t%d\n", path, klo, khi > kept
  na = 0; split("", gone)
}
left > 0 || right > 0 {
  c = substr($0, 1, 1)
  if (c == " ") { left--; right--; line++; next }
  if (c == "-") { left--; gone[bare($0)]++; next }
  if (c == "+") { right--; if (path != "") { na++; at[na] = line; key[na] = bare($0) } line++; next }
  if (c == "\\") next
}
substr($0, 1, 1) == "\001" { flush(); path = ""; pre = tag[substr($0, 2)]; next }
/^\+\+\+ / { flush(); path = substr($0, 5); sub(/\t$/, "", path); if (path ~ /^b\//) path = pre substr(path, 3); else path = ""; next }
/^@@ / {
  split($2, o, ",")
  left = (o[2] == "") ? 1 : o[2] + 0
  split($3, n, ",")
  line = substr(n[1], 2) + 0
  right = (n[2] == "") ? 1 : n[2] + 0
}
END { flush() }
