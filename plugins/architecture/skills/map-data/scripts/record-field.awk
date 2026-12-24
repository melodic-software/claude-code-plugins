function field(line, key,    re, s, i) {
  re = "\"" key "\":\""
  i = index(line, re)
  if (i == 0) return ""
  s = substr(line, i + length(re))
  i = index(s, "\"")
  if (i == 0) return ""
  return substr(s, 1, i - 1)
}
