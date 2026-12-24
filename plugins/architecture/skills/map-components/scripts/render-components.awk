function emit_facts() {
  printf "status\tok\n"
  printf "meta\tcontainer_name\t%s\n", safe(name[chosen])
  printf "meta\tcontainer_id\t%s\n", safe(chosen)
  printf "meta\taggregated\t%s\n", aggregated
  printf "meta\taggregate_note\t%s\n", note
  printf "meta\tthin\t%s\n", thin
  printf "meta\tcomponents\t%d\n", ncomp
  printf "meta\tedges\t%d\n", ninternal
  printf "meta\texternal\t%d\n", nexternal
  printf "meta\tunresolved\t%d\n", nunresolved
  printf "meta\toutside\t%d\n", noutside
  printf "meta\tset_aside\t%d\n", nset
  printf "meta\tviolations\t%d\n", nviol
  printf "meta\tlayers_declared\t%s\n", (nlayers > 0 ? "yes" : "no")
}
function emit_evidence(   i, j, a, b, t, er, eorder, ekey) {
  er = 0
  for (i = 1; i <= ne; i++) {
    if (!(efrom[i] in reached)) continue
    er++
    eorder[er] = i
    ekey[i] = name[efrom[i]] "\t" name_of_to(i) "\t" ekind[i] "\t" eevidence[i]
  }
  for (i = 1; i <= er; i++)
    for (j = i + 1; j <= er; j++) {
      a = eorder[i]
      b = eorder[j]
      if (ekey[b] < ekey[a]) { t = eorder[i]; eorder[i] = eorder[j]; eorder[j] = t }
    }
  for (i = 1; i <= er; i++) {
    a = eorder[i]
    printf "row\t| %s | %s | %s | %s |\n", md(safe(name[efrom[a]])), md(safe(name_of_to(a))), md(safe(ekind[a])), md(safe(eevidence[a]))
    if (eclass[a] == "project" && (edge_to[a] in reached) && is_violation(efrom[a], edge_to[a]))
      printf "vio\t| %s | %s | %s |\n", md(safe(name[efrom[a]])), md(safe(name[edge_to[a]])), md(safe(eevidence[a]))
    if (eclass[a] == "unresolved")
      printf "unr\t| %s | %s | %s |\n", md(safe(name[efrom[a]])), md(safe(edge_to[a])), md(safe(eevidence[a]))
  }
}
END {
  classify_edges()
  mark_stray_manifests()
  if (count_projects() == 0 && container == "") {
    printf "status\tempty\n"
    exit
  }
  find_deployables()
  if (container != "") choose_named_container()
  else choose_only_container()
  collect_components()
  count_projects_outside()
  count_edges()
  thin = (ncomp <= 1 || ninternal == 0) ? "yes" : "no"
  group_components()
  aggregate_over_threshold()
  emit_facts()
  if (thin == "yes") {
    printf "meta\tdrawn_edges\t0\n"
  } else if (aggregated == "yes") {
    emit_aggregated()
  } else {
    emit_components()
  }
  emit_evidence()
}
