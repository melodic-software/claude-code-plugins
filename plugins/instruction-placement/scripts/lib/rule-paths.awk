function emit(v,   a, b) {
  gsub(/^[[:space:]]+/, "", v); gsub(/[[:space:]]+$/, "", v)
  a = substr(v, 1, 1); b = substr(v, length(v), 1)
  if (length(v) > 1 && ((a == "\"" && b == "\"") || (a == "'" && b == "'")))
    v = substr(v, 2, length(v) - 2)
  if (v == "") return
  if (each) printf "%s\t", FILENAME
  print v
}
function emit_list(line,   part, depth, q, n, i, c) {
  part = ""; depth = 0; q = ""
  n = length(line)
  for (i = 1; i <= n; i++) {
    c = substr(line, i, 1)
    if (q != "") { if (c == q) q = ""; part = part c; continue }
    if ((c == "\"" || c == "'") && part ~ /^[[:space:]]*$/) { q = c; part = part c; continue }
    if (c == "{") depth++
    else if (c == "}") depth--
    else if (c == "," && depth == 0) { emit(part); part = ""; continue }
    part = part c
  }
  emit(part)
}
FNR == 1 { done = 0; inpaths = 0 }
done { next }
FNR == 1 && $0 != "---" { done = 1; next }
FNR == 1 { next }
$0 == "---" { done = 1; next }

/^paths:[[:space:]]*\[/ {
  line = $0
  sub(/^paths:[[:space:]]*\[/, "", line)
  sub(/\][^]]*$/, "", line)
  emit_list(line)
  next
}

/^paths:[[:space:]]*$/ { inpaths = 1; next }

/^paths:[[:space:]]*[^[:space:]]/ {
  line = $0
  sub(/^paths:[[:space:]]*/, "", line)
  c = substr(line, 1, 1)
  if (c == "\"" || c == "'") {
    end = index(substr(line, 2), c)
    if (end > 0) emit_list(substr(line, 2, end - 1))
    next
  }
  if (c ~ /[*@`|>&!%{#]/) next
  sub(/[[:space:]]+#.*$/, "", line)
  if (line ~ /^(~|null|Null|NULL|true|True|TRUE|false|False|FALSE)$/) next
  emit_list(line)
  next
}
inpaths && /^[[:space:]]+-[[:space:]]*/ {
  v = $0
  sub(/^[[:space:]]+-[[:space:]]*/, "", v)
  emit(v)
  next
}
inpaths && /^[^[:space:]]/ { inpaths = 0 }
