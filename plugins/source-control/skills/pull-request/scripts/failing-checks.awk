{
  gsub(/\033\][^\007\033]*(\007|\033\\)/, "")
  gsub(/\033\[[0-9;?]*[A-Za-z]/, "")
  sub(/[ \t\r]+$/, "")
  n = ""
  d = ""
  if ($0 ~ /^[ \t]*not ok [0-9]+/) {
    if (toupper($0) ~ /# *(TODO|SKIP)/) next
    n = $0; sub(/^[ \t]*not ok [0-9]+( -)? */, "", n)
  } else if ($0 ~ /^(FAILED|ERROR) /) {
    n = $0; sub(/^[A-Z]+ /, "", n)
    p = 0
    if ((s = index(n, " - ")) > 0 && (b = index(n, "[")) > 0 && b < s && (c = index(substr(n, b), "]")) > 0) p = b + c - 1
    if ((i = index(substr(n, p + 1), " - ")) > 0) { i += p; d = substr(n, i + 3); n = substr(n, 1, i - 1) }
  } else if ($0 ~ /^[ \t]*--- FAIL:/) {
    n = $0; sub(/^[ \t]*--- FAIL: */, "", n); sub(/ \(.*$/, "", n)
  } else if ($0 ~ /^FAIL: \[[0-9]+\]/) {
    n = $0; sub(/^FAIL: \[[0-9]+\] */, "", n)
    if ((i = index(n, " — ")) > 0) { d = substr(n, i + length(" — ")); n = substr(n, 1, i - 1) }
  } else if (match($0, /^FAIL [^ ]+ \(exit [0-9]+\)/)) {
    n = substr($0, 6, RLENGTH - 5)
  } else if ($0 ~ /^[ \t]*\[-\]/) {
    n = $0; sub(/^[ \t]*\[-\] */, "", n); sub(/ [0-9.]+ ?m?s( \(.*\))?$/, "", n)
  } else if ($0 ~ /^[ \t]*Failed [^ ]+ \[/) {
    n = $0; sub(/^[ \t]*Failed /, "", n); sub(/ \[.*$/, "", n)
  } else if ($0 ~ /^[ \t]*(✖|✕|×)( |$)/) {
    n = $0; sub(/^[ \t]*(✖|✕|×) */, "", n); sub(/ \([0-9.]+ ?m?s\)$/, "", n)
    if (n == "failing tests:") next
  } else next
  if (n == "") n = "<unnamed>"
  gsub(/\t/, " ", n)
  gsub(/\t/, " ", d)
  print n "\t" d
}
