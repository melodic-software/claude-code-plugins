function norm(n) { n = tolower(n); gsub(/[-_.]+/, "-", n); return n }
function pkg(n, d) { printf "pkg\t%s\t%s\n", norm(n), tidy(d) }
function path(p, d, n) { printf "path\t%s\t%s\t%s\n", p, tidy(d), norm(n) }
function pep508(s, decl,    t, name, rest, u) {
  t = s
  sub(/[[:space:]]*;.*$/, "", t)
  t = trim(t)
  if (!match(t, /^[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?/)) { unread(decl); return }
  name = substr(t, 1, RLENGTH)
  rest = substr(t, RLENGTH + 1)
  sub(/^[[:space:]]*\[[^]]*\]/, "", rest)
  rest = trim(rest)
  if (rest ~ /^@/) {
    u = trim(substr(rest, 2))
    if (u ~ /^file:/) { sub(/^file:/, "", u); path(u, decl, name) }
    else pkg(name, decl)
  } else if (rest == "" || rest ~ /^([<>=!~(]|===)/) pkg(name, decl)
  else unread(decl)
}
