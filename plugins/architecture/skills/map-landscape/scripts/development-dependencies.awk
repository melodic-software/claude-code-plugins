function deplist(v,   n, list, parts, i, out) {
  n = arraycount(v)
  if (n == 0) return ""
  list = arraylist(v, "`, `")
  if (n <= 10) return "`" list "`"
  split(list, parts, "`, `")
  out = ""
  for (i = 1; i <= 10; i++) out = out (i > 1 ? ", " : "") "`" parts[i] "`"
  gsub(/`+/, "`", out)
  return out " (+" (n - 10) ")"
}
/^[[:space:]]*\{"name":/ {
  d = deplist(field($0, "dev_dependencies"))
  if (d != "") rows[++n] = sprintf("- %s: %s", unquote(field($0, "name")), d)
}
END { for (i = 1; i <= n; i++) print rows[i] }
