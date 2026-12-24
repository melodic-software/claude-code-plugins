function unread(decl) { printf "unread\t%s\n", decl }
BEGIN { sq = "\047"; q = "\"" }
{ line = $0; sub(/\r$/, "", line) }
line ~ /^packages[[:space:]]*:/ {
  value = line
  sub(/^packages[[:space:]]*:[[:space:]]*/, "", value)
  sub(/[[:space:]]+#.*$/, "", value)
  if (value == "" || value ~ /^#/) inlist = 1
  else { inlist = 0; unread(line) }
  next
}
line ~ /^[^[:space:]#-]/ { inlist = 0; next }
inlist && line ~ /^[[:space:]]*-[[:space:]]+/ {
  item = line
  sub(/^[[:space:]]*-[[:space:]]+/, "", item)
  sub(/[[:space:]]+#.*$/, "", item)
  sub(/[[:space:]]+$/, "", item)
  g = item
  first = substr(g, 1, 1)
  if ((first == q || first == sq) && length(g) > 1 && substr(g, length(g), 1) == first) g = substr(g, 2, length(g) - 2)
  printf "workspace\t%s\t- %s\n", g, item
}
