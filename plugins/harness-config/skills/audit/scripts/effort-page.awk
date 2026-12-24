function rtrim(s) { sub(/[ \t\r]+$/, "", s); return s }
function cell(s) { gsub(/`/, "", s); sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
{ line = rtrim($0) }
line ~ /^(```|~~~)/ { fence = !fence; next }
fence { next }
line ~ /^#+[ \t]/ {
  sect = ""
  if (line == "### Adjust effort level" && !seen_adjust) { sect = "adjust"; seen_adjust = 1 }
  if (line == "#### Choose an effort level" && !seen_choose) { sect = "choose"; seen_choose = 1 }
  tbl = 0; item = 0
  next
}
sect == "adjust" {
  if (line ~ /^\|/ && tbl < 2) {
    if (tbl == 0) {
      tbl = 1; hdr = 1
      n = split(line, c, "|")
      for (i = 2; i < n; i++) if (cell(c[i]) == "Levels") lcol = i
      next
    }
    if (hdr == 1) { hdr = 0; next }
    nA++; A[nA] = line
    if (lcol) {
      split(line, c, "|"); m = split(c[lcol], lv, ",")
      for (j = 1; j <= m; j++) { v = cell(lv[j]); if (v != "" && !(v in LV)) { LV[v] = 1; nL++; L[nL] = v } }
    }
    next
  }
  if (tbl == 1) tbl = 2
  if (line ~ /^[0-9]+\.[ \t]/) {
    if (tolower(line) ~ /default/) { item = 1; nD++; D[nD] = line; sub(/^[0-9]+\.[ \t]+/, "", D[nD]); next }
    item = 0; next
  }
  if (item && line ~ /^[ \t]+[^ \t]/) { nD++; D[nD] = line; next }
  item = 0
  next
}
sect == "choose" && line ~ /^\|/ && !choose_done {
  if (!ctbl) { ctbl = 1; chdr = 1; next }
  if (chdr == 1) { chdr = 0; next }
  split(line, c, "|"); nC++; C[nC] = line; CK[nC] = cell(c[2])
  next
}
sect == "choose" && ctbl { choose_done = 1 }
END {
  if (!seen_adjust) { print "E\tno-adjust-heading"; exit }
  if (!lcol) { print "E\tno-levels-column"; exit }
  if (!nL) { print "E\tno-levels"; exit }
  if (!nD) { print "E\tno-defaults-item"; exit }
  if (!seen_choose) { print "E\tno-choose-heading"; exit }
  if (!ctbl) { print "E\tno-choose-table"; exit }
  k = 0
  for (i = 1; i <= nC; i++) if (CK[i] in LV) k++
  if (!k) { print "E\tno-level-rows"; exit }
  for (i = 1; i <= nL; i++) print "L\t" L[i]
  for (i = 1; i <= nC; i++) if (CK[i] in LV) print "C\t" C[i]
  for (i = 1; i <= nA; i++) print "A\t" A[i]
  for (i = 1; i <= nD; i++) print "D\t" D[i]
}
