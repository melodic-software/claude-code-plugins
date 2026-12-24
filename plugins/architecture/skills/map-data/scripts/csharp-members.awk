function open_block(   h, nw, w, i, name, ty) {
  h = buf
  buf = ""
  gsub(/\[[A-Za-z][^]]*\]/, " ", h)
  depth++
  if (match(h, /(^|[ \t])(class|struct|record|interface)[ \t]+((class|struct)[ \t]+)?[A-Za-z_][A-Za-z0-9_]*/)) {
    nw = split(substr(h, RSTART, RLENGTH), w, " ")
    cls[depth] = w[nw]
    return
  }
  if (!((depth - 1) in cls)) return
  if (h ~ /[^A-Za-z0-9_<>?,. \t]/) return
  nw = split(h, w, " ")
  name = w[nw]
  if (name !~ /^[A-Za-z_][A-Za-z0-9_]*$/) return
  i = 1
  while (i < nw && (w[i] in mod)) i++
  if (i >= nw || w[i] == "enum" || w[i] == "event") return
  ty = ""
  for (; i < nw; i++) ty = ty w[i]
  print module "\t" cls[depth - 1] "\t" name "\t" ty
}
BEGIN {
  n = split("public private protected internal virtual override new static readonly required abstract sealed unsafe partial extern volatile", m, " ")
  for (i = 1; i <= n; i++) mod[m[i]] = 1
}
FNR == 1 {
  for (k in cls) delete cls[k]
  depth = 0
  buf = ""
  f = FILENAME
  sub(/^\.\//, "", f)
  module = index(f, "/") ? substr(f, 1, index(f, "/") - 1) : "."
}
/^[ \t]*#/ { next }
{
  line = $0
  sub(/\r$/, "", line)
  sub(/\/\/.*$/, "", line)
  while (line != "") {
    if (!match(line, /[{};]/)) { buf = buf " " line; break }
    buf = buf " " substr(line, 1, RSTART - 1)
    d = substr(line, RSTART, 1)
    line = substr(line, RSTART + 1)
    if (d == "{") open_block()
    else if (d == "}") { delete cls[depth]; if (depth > 0) depth--; buf = "" }
    else buf = ""
  }
}
