function bfs(start,   q, qh, qt, cur, i) {
  if (!(start in is_project)) return
  qh = 1
  qt = 1
  q[1] = start
  reached[start] = 1
  while (qh <= qt) {
    cur = q[qh]
    qh++
    for (i = 1; i <= ne; i++) {
      if (eclass[i] != "project") continue
      if (efrom[i] != cur) continue
      if (edge_to[i] in reached) continue
      if (!(edge_to[i] in is_project)) continue
      reached[edge_to[i]] = 1
      qt++
      q[qt] = edge_to[i]
    }
  }
}
function classify_edges(   i) {
  for (i = 1; i <= ne; i++) {
    if (ekind[i] == "project" && estatus[i] != "unresolved" && (efrom[i] in is_project) && (edge_to[i] in is_project)) eclass[i] = "project"
    else if (ekind[i] == "package") eclass[i] = "package"
    else if (ekind[i] == "project") eclass[i] = "unresolved"
    else eclass[i] = "other"
    if (eclass[i] == "project") { linked[efrom[i]] = 1; linked[edge_to[i]] = 1 }
    if (eclass[i] == "project" && !(efrom[i] in is_test)) indegree[edge_to[i]]++
  }
}
function mark_stray_manifests(   i, id, anchor, nanchor) {
  nanchor = 0
  for (i = 1; i <= nn; i++) {
    id = nid[i]
    if (!(id in is_project) || (id in is_test)) continue
    if (!(id in linked) && eco[id] != "dotnet") continue
    if (!(eco[id] in anchor)) { anchor[eco[id]] = 1; nanchor++ }
  }
  for (i = 1; i <= nn; i++) {
    id = nid[i]
    if ((id in is_project) && !(id in is_test) && !(id in linked) && nanchor > 0 && !(eco[id] in anchor)) stray[id] = 1
  }
}
function count_projects(   i, nproj) {
  nproj = 0
  for (i = 1; i <= nn; i++) if (nid[i] in is_project) nproj++
  return nproj
}
function find_deployables(   i, id) {
  nr = 0
  for (i = 1; i <= nn; i++) {
    id = nid[i]
    if (!(id in is_project) || (id in is_test) || (id in stray)) continue
    if (indegree[id] + 0 == 0) roots[++nr] = id
  }
  delete reached
  for (i = 1; i <= nr; i++) bfs(roots[i])
  nu_un = 0
  ntest = 0
  for (i = 1; i <= nn; i++) {
    id = nid[i]
    if (!(id in is_project)) continue
    if (id in is_test) { tests[++ntest] = id; continue }
    if (id in stray) continue
    if (!(id in reached)) unreached[++nu_un] = id
  }
}
function choose_named_container(   i, id, hits, hit) {
  chosen = ""
  if (container in is_project) chosen = container
  else {
    hits = 0
    for (i = 1; i <= nn; i++) {
      id = nid[i]
      if (!(id in is_project)) continue
      if (path[id] == container) { chosen = id; break }
    }
    if (chosen == "") {
      for (i = 1; i <= nn; i++) {
        id = nid[i]
        if (!(id in is_project)) continue
        if (name[id] == container) { hits++; hit[hits] = id }
      }
      if (hits == 1) chosen = hit[1]
      else if (hits == 0) {
        printf "status\terror\tcontainer not found: %s\n", safe(container)
        exit
      } else {
        printf "status\terror\tcontainer name is ambiguous: %s\n", safe(container)
        sort_ids(hit, hits)
        for (i = 1; i <= hits; i++) printf "choice\t%s\t%s\n", safe(name[hit[i]]), safe(hit[i])
        exit
      }
    }
  }
}
function choose_only_container(   i, cands, ncand) {
  ncand = 0
  for (i = 1; i <= nr; i++) cands[++ncand] = roots[i]
  for (i = 1; i <= nu_un; i++) cands[++ncand] = unreached[i]
  if (ncand == 0) for (i = 1; i <= ntest; i++) cands[++ncand] = tests[i]
  if (ncand == 1 && nr == 1 && nu_un == 0) {
    chosen = roots[1]
  } else {
    if (nr == 0 && nu_un == 0)
      printf "status\tchoice\tevery root is a test project, and a test project is not a deployable; pass --container to chart one anyway. Charting every deployable is map-containers.\n"
    else if (nr == 0)
      printf "status\tchoice\tno indegree-zero deployable; pass --container. Charting every deployable is map-containers.\n"
    else
      printf "status\tchoice\tseveral deployables; pass --container. Charting every deployable is map-containers.\n"
    sort_ids(cands, ncand)
    for (i = 1; i <= ncand; i++) printf "choice\t%s\t%s\n", safe(name[cands[i]]), safe(cands[i])
    exit
  }
}
function collect_components(   i, id) {
  delete reached
  bfs(chosen)
  ncomp = 0
  for (i = 1; i <= nn; i++) {
    id = nid[i]
    if ((id in is_project) && (id in reached)) comps[++ncomp] = id
  }
  sort_ids(comps, ncomp)
}
function count_projects_outside(   i, id) {
  noutside = 0
  nset = 0
  for (i = 1; i <= nn; i++) {
    id = nid[i]
    if (!(id in is_project) || (id in reached) || (id in is_test)) continue
    if (id in stray) nset++
    else noutside++
  }
}
function count_edges(   i) {
  ninternal = 0
  nexternal = 0
  nunresolved = 0
  nother = 0
  nviol = 0
  for (i = 1; i <= ne; i++) {
    if (!(efrom[i] in reached)) continue
    if (eclass[i] == "project" && (edge_to[i] in reached)) {
      ninternal++
      if (is_violation(efrom[i], edge_to[i])) nviol++
    } else if (eclass[i] == "package") nexternal++
    else if (eclass[i] == "unresolved") nunresolved++
    else nother++
  }
}
function count_groups(   i, g, counted, n) {
  n = 0
  for (i = 1; i <= ncomp; i++) {
    g = gcur[comps[i]]
    if (!(g in counted)) { counted[g] = 1; n++ }
  }
  return n
}
function group_components(   i, id) {
  for (i = 1; i <= ncomp; i++) {
    id = comps[i]
    if (groupby == "namespace") gcur[id] = namespace_of(id)
    else if (groupby == "layer") gcur[id] = layer_of(id)
    else gcur[id] = directory_of(path[id] != "" ? path[id] : id)
  }
}
function aggregate_over_threshold(   i, nu, reduced, round, moved, extra) {
  aggregated = "no"
  note = "Aggregated: no."
  if (thin == "no" && ncomp > threshold + 0) {
    reduced = 0
    nu = count_groups()
    if (nu < ncomp && nu <= threshold + 0) reduced = 1
    for (round = 0; round < 32 && nu > threshold + 0; round++) {
      moved = 0
      for (i = 1; i <= ncomp; i++) {
        if (parent_group(gcur[comps[i]]) != gcur[comps[i]]) moved = 1
      }
      if (!moved) break
      for (i = 1; i <= ncomp; i++) gcur[comps[i]] = parent_group(gcur[comps[i]])
      reduced = 1
      nu = count_groups()
    }
    if (reduced && nu < ncomp) {
      aggregated = "yes"
      extra = ""
      if (nu > threshold + 0) extra = " The coarser groups are still above the threshold."
      note = sprintf("Aggregated: yes. %d components exceeded the node threshold of %d, so this view draws %d %s groups.%s No component was dropped. Every declared reference is in the evidence table.", ncomp, threshold + 0, nu, groupby, extra)
    } else {
      note = sprintf("Over the node threshold of %d (%d components). No coarser grouping reduced the view, so every component is drawn. No component was dropped.", threshold + 0, ncomp)
    }
  }
}
