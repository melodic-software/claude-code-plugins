function alias(s,   a) {
  a = s
  gsub(/[^A-Za-z0-9]/, "_", a)
  if (a ~ /^[0-9]/) a = "n_" a
  return a
}
function uniq(a,   c, cand) {
  cand = a
  c = 1
  while (cand in taken) { c++; cand = a "_" c }
  taken[cand] = 1
  return cand
}
function safe(s) {
  gsub(/\\/, "/", s)
  gsub(/"/, "\047", s)
  gsub(/\t/, " ", s)
  return s
}
function primary(list,   parts) {
  split(list, parts, ",")
  return parts[1]
}
function owner_of(k,   seg) {
  split(k, seg, "/")
  return (seg[2] == "" ? "unknown" : seg[1])
}
function emit_node(k, rel) {
  printf "node\t%s\t%s\t%s\t%s\t%s\t%s\n", aliasof[k], k, safe(ndisp[k]), rel, safe(ndesc[k]), safe(owner_of(k))
}
/^[[:space:]]*\{"name":/ {
  name = unquote(field($0, "name"))
  owner = unquote(field($0, "owner"))
  key = (owner == "unknown" || owner == "" ? name : owner "/" name)
  run = unquote(field($0, "runtime"))
  fw = unquote(field($0, "target_framework"))
  desc = primary(run)
  if (fw != "unknown" && fw != "") desc = desc ", " fw
  if (desc == "unknown" || desc == "") desc = "no probed runtime"
  if (unquote(field($0, "archived")) == "true") desc = "archived, " desc
  order[++ln] = key
  ldesc[key] = desc
  ldisp[key] = name
  localkey[name] = key
  next
}
/^[[:space:]]*\{"from":/ {
  from = unquote(field($0, "from"))
  to = unquote(field($0, "to"))
  type = unquote(field($0, "type"))
  rel = unquote(field($0, "relation"))
  cnt = unquote(field($0, "count")) + 0
  ++en
  efrom[en] = from
  etarget[en] = to
  elabel[en] = type " (" cnt ")"
  if (!(to in seen)) { seen[to] = 1; tos[++tn] = to }
  torel[to] = rel
  weight[to] += cnt
  next
}
END {
  for (i = 1; i <= ln; i++) {
    k = order[i]
    split(k, oseg, "/")
    isnode[k] = 1
    if (subject_owner != "unknown" && oseg[2] != "" && oseg[1] != subject_owner)
      nrel[k] = "external"
    else
      nrel[k] = "internal"
    ndesc[k] = ldesc[k]
    ndisp[k] = (nrel[k] == "external" ? k : ldisp[k])
  }
  for (i = 1; i <= tn; i++) {
    k = tos[i]
    if (k in isnode) continue
    isnode[k] = 1
    nrel[k] = torel[k]
    ndesc[k] = "not checked out here"
    ndisp[k] = k
    if (nrel[k] == "internal") {
      split(k, oseg, "/")
      if (oseg[2] != "") ndisp[k] = oseg[2]
    }
  }
  ni = 0
  ne = 0
  for (k in isnode) {
    if (nrel[k] == "internal") ints[++ni] = k
    else exts[++ne] = k
  }
  for (i = 1; i <= ni; i++) sortkey[ints[i]] = owner_of(ints[i]) "\t" ndisp[ints[i]]
  for (i = 1; i <= ni; i++)
    for (j = i + 1; j <= ni; j++)
      if (sortkey[ints[j]] < sortkey[ints[i]]) { t = ints[i]; ints[i] = ints[j]; ints[j] = t }
  for (i = 1; i <= ne; i++)
    for (j = i + 1; j <= ne; j++) {
      a = exts[i]; b = exts[j]
      if (weight[b] > weight[a] || (weight[b] == weight[a] && b < a)) { exts[i] = b; exts[j] = a }
    }
  for (i = 1; i <= ni; i++) aliasof[ints[i]] = uniq(alias(ints[i]))
  for (i = 1; i <= ne; i++) aliasof[exts[i]] = uniq(alias(exts[i]))
  for (i = 1; i <= ni; i++) drawn[ints[i]] = 1
  shown_ext = 0
  for (i = 1; i <= ne; i++) {
    if (i > top && !(exts[i] in ldesc)) continue
    drawn[exts[i]] = 1
    shown_ext++
  }
  for (i = 1; i <= ni; i++) emit_node(ints[i], "internal")
  for (i = 1; i <= ne; i++) if (exts[i] in drawn) emit_node(exts[i], "external")
  drawn_edges = 0
  unresolved = 0
  for (i = 1; i <= en; i++) {
    fk = localkey[efrom[i]]
    if (fk == "" || !(fk in isnode)) { unresolved++; continue }
    if (!(etarget[i] in drawn)) continue
    printf "edge\t%s\t%s\t%s\n", aliasof[fk], aliasof[etarget[i]], elabel[i]
    drawn_edges++
  }
  printf "omit\t%d\n", ne - shown_ext
  printf "stat\t%d\t%d\t%d\t%d\t%d\t%d\n", ni, ne, ni + shown_ext, en, drawn_edges, unresolved
}
