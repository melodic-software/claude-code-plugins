function cell(v) { return (v == "" ? "unknown" : md(v)) }
function deplist(v,   n, list, parts, i, out) {
  n = arraycount(v)
  if (n == 0) return "(none)"
  list = arraylist(v, ", ")
  if (n <= 10) return md(list)
  split(list, parts, ", ")
  out = ""
  for (i = 1; i <= 10; i++) out = out (i > 1 ? ", " : "") parts[i]
  return md(out) " (+" (n - 10) ")"
}
/^[[:space:]]*\{"name":/ {
  name = unquote(field($0, "name"))
  rows[++n] = sprintf("| %s | %s | %s | %s | %s | %s | %s |", \
    md(name) (unquote(field($0, "archived")) == "true" ? " (archived)" : ""), \
    cell(unquote(field($0, "owner"))), \
    cell(unquote(field($0, "target_framework"))), \
    cell(gensub_commas(unquote(field($0, "runtime")))), \
    deplist(field($0, "dependencies")), \
    cell(gensub_commas(unquote(field($0, "tooling")))), \
    cell(unquote(field($0, "last_touched"))))
  keys[n] = name
}
function gensub_commas(v) { gsub(/,/, ", ", v); return v }
END {
  for (i = 1; i <= n; i++)
    for (j = i + 1; j <= n; j++)
      if (keys[j] < keys[i]) {
        t = keys[i]; keys[i] = keys[j]; keys[j] = t
        t = rows[i]; rows[i] = rows[j]; rows[j] = t
      }
  for (i = 1; i <= n; i++) print rows[i]
}
