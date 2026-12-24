function alias_of(s,   a) {
  a = s
  gsub(/[^A-Za-z0-9]/, "_", a)
  if (a == "") a = "x"
  return "cmp_" a
}
function uniq(a,   c, cand) {
  cand = a
  c = 1
  while (cand in taken) { c++; cand = a "_" c }
  taken[cand] = 1
  return cand
}
function edge_label(kind, evidence) {
  if (evidence ~ /ProjectReference/) return "ProjectReference"
  if (kind == "project") return "project"
  return kind
}
function group_key(g) {
  if (groupby == "layer") {
    if (g in layer_index) return sprintf("0%04d", layer_index[g])
    return "1" g
  }
  return g
}
function collect_groups(   i, g) {
  ng = 0
  delete gseen
  for (i = 1; i <= ncomp; i++) {
    g = gcur[comps[i]]
    if (g in gseen) continue
    gseen[g] = 1
    groups[++ng] = g
  }
  for (i = 1; i <= ng; i++)
    for (j = i + 1; j <= ng; j++)
      if (group_key(groups[j]) < group_key(groups[i])) {
        t = groups[i]; groups[i] = groups[j]; groups[j] = t
      }
}
function diagram_open() {
  printf "puml\ttitle Components of %s\n", safe(name[chosen])
  printf "puml\tContainer_Boundary(c4box, \"%s\", $descr=\"deployable\") {\n", safe(name[chosen])
  printf "lc4\tspecification {\n"
  printf "lc4\t  element softwareSystem\n"
  printf "lc4\t  element container\n"
  printf "lc4\t  element boundary\n"
  printf "lc4\t  element component\n"
  printf "lc4\t}\n"
  printf "lc4\tmodel {\n"
  printf "lc4\t  c4system = softwareSystem \"%s\" {\n", safe(name[chosen])
  printf "lc4\t    c4container = container \"%s\" {\n", safe(name[chosen])
  printf "lc4\t      description \"deployable\"\n"
}
function container_close() {
  printf "puml\t}\n"
  printf "lc4\t    }\n"
  printf "lc4\t  }\n"
}
function lc4_rel(from, to, label, vio) {
  if (vio) {
    printf "lc4\t  %s -> %s \"%s\" {\n", from, to, label
    printf "lc4\t    style {\n"
    printf "lc4\t      color red\n"
    printf "lc4\t    }\n"
    printf "lc4\t  }\n"
  } else {
    printf "lc4\t  %s -> %s \"%s\"\n", from, to, label
  }
}
function lc4_close() {
  printf "lc4\t}\n"
  printf "lc4\tviews {\n"
  printf "lc4\t  view components of c4system.c4container {\n"
  printf "lc4\t    title \"Components of %s\"\n", safe(name[chosen])
  printf "lc4\t    include *\n"
  printf "lc4\t  }\n"
  printf "lc4\t}\n"
}
function emit_components(   i, id, g, gi, members, nm, label, vio) {
  collect_groups()
  diagram_open()
  for (gi = 1; gi <= ng; gi++) {
    g = groups[gi]
    printf "puml\t  Boundary(grp_%d, \"%s\", \"%s\") {\n", gi - 1, safe(g), groupby
    printf "lc4\t      grp_%d = boundary \"%s\" {\n", gi - 1, safe(g)
    nm = 0
    for (i = 1; i <= ncomp; i++) {
      id = comps[i]
      if (gcur[id] != g) continue
      members[++nm] = id
    }
    sort_ids(members, nm)
    for (i = 1; i <= nm; i++) {
      id = members[i]
      alias[id] = uniq(alias_of(id))
      fqn[id] = "c4system.c4container.grp_" (gi - 1) "." alias[id]
      printf "puml\t    Component(%s, \"%s\", \"%s\", \"%s\")\n", alias[id], safe(name[id]), safe(eco[id]), safe(path[id] != "" ? path[id] : id)
      printf "lc4\t        %s = component \"%s\" {\n", alias[id], safe(name[id])
      printf "lc4\t          technology \"%s\"\n", safe(eco[id])
      printf "lc4\t          description \"%s\"\n", safe(path[id] != "" ? path[id] : id)
      printf "lc4\t        }\n"
    }
    printf "puml\t  }\n"
    printf "lc4\t      }\n"
  }
  container_close()
  for (i = 1; i <= ne; i++) {
    if (eclass[i] != "project") continue
    if (!(efrom[i] in reached) || !(edge_to[i] in reached)) continue
    label = edge_label(ekind[i], eevidence[i])
    vio = is_violation(efrom[i], edge_to[i])
    if (vio) label = label ", layer violation"
    printf "puml\tRel(%s, %s, \"%s\"%s)\n", alias[efrom[i]], alias[edge_to[i]], label, (vio ? ", $tags=\"layer-violation\"" : "")
    lc4_rel(fqn[efrom[i]], fqn[edge_to[i]], label, vio)
  }
  lc4_close()
  printf "meta\tdrawn_edges\t%d\n", ninternal
}
function emit_aggregated(   i, g, gi, label, key, fc, tc, nm) {
  collect_groups()
  diagram_open()
  for (gi = 1; gi <= ng; gi++) {
    g = groups[gi]
    nm = 0
    for (i = 1; i <= ncomp; i++) if (gcur[comps[i]] == g) nm++
    galias[g] = uniq(alias_of(g))
    printf "puml\t  Boundary(grp_%d, \"%s\", \"%s\") {\n", gi - 1, safe(g), groupby
    printf "puml\t    Component(%s, \"%s\", \"aggregate\", \"%d components\")\n", galias[g], safe(g), nm
    printf "puml\t  }\n"
    printf "lc4\t      %s = component \"%s\" {\n", galias[g], safe(g)
    printf "lc4\t        technology \"aggregate\"\n"
    printf "lc4\t        description \"%d components\"\n", nm
    printf "lc4\t      }\n"
  }
  container_close()
  np = 0
  for (i = 1; i <= ne; i++) {
    if (eclass[i] != "project") continue
    if (!(efrom[i] in reached) || !(edge_to[i] in reached)) continue
    fc = gcur[efrom[i]]
    tc = gcur[edge_to[i]]
    if (fc == tc) continue
    key = fc "\t" tc
    if (!(key in pair_count)) {
      pair_count[key] = 0
      pair_order[++np] = key
      pair_from[key] = fc
      pair_to[key] = tc
      pair_label[key] = edge_label(ekind[i], eevidence[i])
      pair_vio[key] = 0
    }
    pair_count[key]++
    if (is_violation(efrom[i], edge_to[i])) pair_vio[key] = 1
  }
  for (i = 1; i <= np; i++)
    for (j = i + 1; j <= np; j++)
      if (pair_order[j] < pair_order[i]) {
        t = pair_order[i]; pair_order[i] = pair_order[j]; pair_order[j] = t
      }
  for (i = 1; i <= np; i++) {
    key = pair_order[i]
    label = pair_label[key]
    if (pair_count[key] > 1) label = label " (" pair_count[key] ")"
    if (pair_vio[key]) label = label ", layer violation"
    printf "puml\tRel(%s, %s, \"%s\"%s)\n", galias[pair_from[key]], galias[pair_to[key]], label, (pair_vio[key] ? ", $tags=\"layer-violation\"" : "")
    lc4_rel("c4system.c4container." galias[pair_from[key]], "c4system.c4container." galias[pair_to[key]], label, pair_vio[key])
  }
  lc4_close()
  printf "meta\tdrawn_edges\t%d\n", np
}
