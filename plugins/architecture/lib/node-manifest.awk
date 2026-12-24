function unread(decl) { printf "unread\t%s\n", decl }
function shown(kind, tok) { return kind == "obj" ? "{...}" : kind == "arr" ? "[...]" : tok }
function skipped(kind) { return (kind == "obj" || kind == "arr") ? "skip" : "" }
function glob(kind, tok) {
  if (kind == "str") printf "workspace\t%s\t%s\n", substr(tok, 2, length(tok) - 2), tok
  else unread(shown(kind, tok))
  return skipped(kind)
}
function handle(kind, tok,    k1, k2) {
  if (d == 0) {
    if (kind == "obj") return "push"
    unread(shown(kind, tok))
    return skipped(kind)
  }
  k1 = key[1]
  if (d == 1) {
    if (k1 == "name" && kind == "str") { print "name\t" substr(tok, 2, length(tok) - 2); return "" }
    if (k1 == "workspaces") {
      if (kind == "obj" || kind == "arr") return "push"
      unread("\"workspaces\": " tok)
      return ""
    }
    if (k1 in sections) {
      if (kind == "obj") return "push"
      unread("\"" k1 "\": " shown(kind, tok))
    }
    return skipped(kind)
  }
  if (k1 == "workspaces") {
    if (d == 2 && typ[2] == "o") return (key[2] == "packages" && kind == "arr") ? "push" : skipped(kind)
    return glob(kind, tok)
  }
  if (d == 2) {
    k2 = key[2]
    if (kind == "str") {
      spec = substr(tok, 2, length(tok) - 2)
      printf "dep\t%s\t%s\t%s\t\"%s\": %s\n", k1, k2, spec, k2, tok
    } else unread("\"" k2 "\": " shown(kind, tok))
  }
  return skipped(kind)
}
{
  line = $0
  sub(/\r$/, "", line)
  buf = buf line "\n"
}
END {
  split("dependencies devDependencies peerDependencies optionalDependencies", names, " ")
  for (i in names) sections[names[i]] = 1
  rest = buf
  d = 0
  skipn = 0
  while (match(rest, /^[[:space:]]*("([^"\\]|\\.)*"|[][{}:,]|[^][[:space:]{}:,"]+)/)) {
    tok = substr(rest, 1, RLENGTH)
    rest = substr(rest, RLENGTH + 1)
    sub(/^[[:space:]]+/, "", tok)
    c = substr(tok, 1, 1)
    if (skipn > 0) {
      if (c == "{" || c == "[") skipn++
      else if (c == "}" || c == "]") { skipn--; if (skipn == 0) st[d] = 3 }
      continue
    }
    if (c == "}" || c == "]") { if (d > 0) d--; st[d] = 3; continue }
    if (c == ",") { st[d] = (typ[d] == "o") ? 0 : 2; continue }
    if (c == ":") { st[d] = 2; continue }
    if (c == "\"" && typ[d] == "o" && st[d] == 0) { key[d] = substr(tok, 2, length(tok) - 2); st[d] = 1; continue }
    kind = (c == "{") ? "obj" : (c == "[") ? "arr" : (c == "\"") ? "str" : "lit"
    act = handle(kind, tok)
    if (act == "push") {
      d++
      typ[d] = (c == "{") ? "o" : "a"
      st[d] = (c == "{") ? 0 : 2
    } else if (act == "skip") skipn = 1
    else st[d] = 3
  }
  if (d != 0 || skipn != 0 || rest !~ /^[[:space:]]*$/) unread("<incomplete or malformed JSON>")
}
