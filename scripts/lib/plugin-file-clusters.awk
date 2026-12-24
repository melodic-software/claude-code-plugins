BEGIN {
  skip["SKILL.md"] = 1; skip["plugin.json"] = 1; skip["README.md"] = 1
  skip["CHANGELOG.md"] = 1; skip["evals.json"] = 1; skip["hooks.json"] = 1
  skip[".gitignore"] = 1
}
{
  sub(/\r$/, "")
  if (substr($0, 1, 8) != "plugins/") next
  rest = substr($0, 9)
  slash = index(rest, "/")
  if (slash == 0) next
  plugin = substr(rest, 1, slash - 1)
  rel = substr(rest, slash + 1)
  if (rel == "") next
  base = rel
  while ((p = index(base, "/")) > 0) base = substr(base, p + 1)
  if (base in skip) next
  cnt[rel]++
  if (cnt[rel] == 1) {
    first[rel] = rel "\t" plugin "\t" $0
  } else {
    if (cnt[rel] == 2) print first[rel]
    print rel "\t" plugin "\t" $0
  }
}
