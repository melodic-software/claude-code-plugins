function strong(v,    k, w, c) {
  idx[v] = ++counter
  low[v] = idx[v]
  stk[++sp] = v
  onstk[v] = 1
  for (k = 1; k <= adjn[v]; k++) {
    w = adjv[v, k]
    if (!(w in idx)) {
      strong(w)
      if (low[w] < low[v]) low[v] = low[w]
    } else if (onstk[w] && idx[w] < low[v]) low[v] = idx[w]
  }
  if (low[v] == idx[v]) {
    c = ++ncomp
    do {
      w = stk[sp--]
      onstk[w] = 0
      comp[w] = c
      size[c]++
      if (!(c in cmin) || w < cmin[c]) cmin[c] = w
    } while (w != v)
  }
}
function witness(c,    s, head, tail, u, k, w, path, x) {
  s = cmin[c]
  split("", seen)
  split("", par)
  queue[1] = s
  seen[s] = 1
  head = 1
  tail = 1
  while (head <= tail) {
    u = queue[head++]
    for (k = 1; k <= adjn[u]; k++) {
      w = adjv[u, k]
      if (comp[w] != c) continue
      if (w == s) {
        path = u
        for (x = u; x != s; ) { x = par[x]; path = x " -> " path }
        return path " -> " s
      }
      if (!(w in seen)) { seen[w] = 1; par[w] = u; queue[++tail] = w }
    }
  }
  return ""
}
BEGIN { FS = "\t" }
{
  if ($1 == "" || $2 == "") next
  key = $1 "\t" $2
  if (key in seen_edge) next
  seen_edge[key] = 1
  if (!($1 in known)) { known[$1] = 1; nodes[++nn] = $1 }
  if (!($2 in known)) { known[$2] = 1; nodes[++nn] = $2 }
  adjv[$1, ++adjn[$1]] = $2
  if ($1 == $2) selfloop[$1] = 1
}
END {
  for (i = 1; i <= nn; i++) if (!(nodes[i] in idx)) strong(nodes[i])
  for (c = 1; c <= ncomp; c++) {
    if (size[c] > 1 || (cmin[c] in selfloop)) print witness(c)
  }
}
