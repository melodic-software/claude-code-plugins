function safe(s) {
  gsub(/\\/, "/", s)
  gsub(/"/, "\047", s)
  gsub(/`/, "\047", s)
  gsub(/[|]/, "/", s)
  gsub(/\t/, " ", s)
  gsub(/\r/, "", s)
  gsub(/\n/, " ", s)
  return s
}
function alias(s,    a) {
  a = s
  gsub(/[^A-Za-z0-9]/, "_", a)
  return "e_" a
}
function uniq(a,    c, cand) {
  cand = a
  c = 1
  while (cand in taken) {
    c++
    cand = a "_" c
  }
  taken[cand] = 1
  return cand
}
function element(kind, store_kind) {
  if (kind == "store" && (store_kind == "sql" || store_kind == "storage" || store_kind == "search")) return "ContainerDb"
  if (kind == "store" && store_kind == "broker") return "ContainerQueue"
  return "Container"
}
BEGIN { focal = "" }
/"focal"[[:space:]]*:/ {
  if (focal == "") focal = jstr($0, "focal")
}
/^[[:space:]]*\{"id":/ {
  cn++
  cid[cn] = jstr($0, "id")
  cname[cn] = jstr($0, "name")
  ckind[cn] = jstr($0, "kind")
  ctech[cn] = jstr($0, "technology")
  cstore[cn] = jstr($0, "store_kind")
  csum[cn] = jstr($0, "summary")
  cev[cn] = jstr($0, "evidence")
  if (ckind[cn] == "store") stores++
  else deployables++
  if (ctech[cn] == "unknown") unknown++
}
/^[[:space:]]*\{"container":/ { modules++ }
/^[[:space:]]*\{"from":/ {
  en++
  efrom[en] = jstr($0, "from")
  edge_to[en] = jstr($0, "to")
  ekind[en] = jstr($0, "kind")
  evia[en] = jstr($0, "via")
  eev[en] = jstr($0, "evidence")
  if (ekind[en] == "shared-infrastructure") shared++
  if (ekind[en] == "uses") uses++
}
/^[[:space:]]*\{"kind":/ {
  fn++
  fkind[fn] = jstr($0, "kind")
  fev[fn] = jstr($0, "evidence")
  fcount[fn] = 0
  if (match($0, /"count":[0-9]+/)) fcount[fn] = substr($0, RSTART + 8, RLENGTH - 8) + 0
  if (fkind[fn] == "excluded-test-projects") excluded += fcount[fn]
  if (fkind[fn] == "dirty-tracked-files") dirty += fcount[fn]
}
END {
  if (focal == "") focal = "system"
  thin = (deployables == 0 ? "yes" : "no")
  out = ENVIRON["OUT_FILE"]
  dialect = ENVIRON["DIALECT"]
  for (i = 1; i <= cn; i++) {
    calias[i] = uniq(alias(cname[i]))
    idalias[cid[i]] = calias[i]
    cdesc[i] = (csum[i] == "" ? ckind[i] : csum[i])
    cel[i] = element(ckind[i], cstore[i])
  }
  for (i = 1; i <= en; i++) {
    if (ekind[i] == "shared-infrastructure") continue
    fa = idalias[efrom[i]]
    ta = idalias[edge_to[i]]
    if (fa == "" || ta == "") continue
    rn++
    rel_from[rn] = fa
    rel_to[rn] = ta
    rel_ev[rn] = eev[i]
  }
  {
    print "# Containers" > out
    print "" > out
    print "C4 container diagram for " safe(focal) ". Dialect: diagram_dialect.system=" dialect ". Modules named on a deployable are contained in it. They are not separate containers. A shared-infrastructure row is one pair of owners of a store and cites the config keys of both. `unknown` is the technology when the manifest named no runtime." > out
    print "" > out
    if (dialect == "none") {
      print "No C4 view is drawn: diagram_dialect.system is unset (no C4 view emitted). The tables below come from the record." > out
    } else if (dialect == "c4-plantuml") {
      print "```plantuml" > out
      print "@startuml" > out
      print "!include <C4/C4_Container>" > out
      print "title Container diagram for " safe(focal) > out
      print "System_Boundary(e_sys, \"" safe(focal) "\") {" > out
      for (i = 1; i <= cn; i++)
        print "  " cel[i] "(" calias[i] ", \"" safe(cname[i]) "\", \"" safe(ctech[i]) "\", \"" safe(cdesc[i]) "\")" > out
      print "}" > out
      for (i = 1; i <= rn; i++)
        print "Rel(" rel_from[i] ", " rel_to[i] ", \"Uses\", \"" safe(rel_ev[i]) "\")" > out
      print "@enduml" > out
    } else {
      print "```likec4" > out
      print "specification {" > out
      print "  element softwareSystem" > out
      print "  element container" > out
      print "  element store {" > out
      print "    style {" > out
      print "      shape storage" > out
      print "    }" > out
      print "  }" > out
      print "  element queue {" > out
      print "    style {" > out
      print "      shape queue" > out
      print "    }" > out
      print "  }" > out
      print "}" > out
      print "model {" > out
      print "  e_sys = softwareSystem \"" safe(focal) "\" {" > out
      for (i = 1; i <= cn; i++) {
        lk = (cel[i] == "ContainerDb" ? "store" : (cel[i] == "ContainerQueue" ? "queue" : "container"))
        print "    " calias[i] " = " lk " \"" safe(cname[i]) "\" {" > out
        print "      technology \"" safe(ctech[i]) "\"" > out
        print "      description \"" safe(cdesc[i]) "\"" > out
        print "    }" > out
      }
      print "  }" > out
      for (i = 1; i <= rn; i++)
        print "  e_sys." rel_from[i] " -> e_sys." rel_to[i] " \"Uses\"" > out
      print "}" > out
      print "views {" > out
      print "  view containers of e_sys {" > out
      print "    title \"Container diagram for " safe(focal) "\"" > out
      print "    include *" > out
      print "  }" > out
      print "}" > out
    }
    if (dialect != "none") print "```" > out
    print "" > out
    print "## Uses" > out
    print "" > out
    print "| from | to | evidence |" > out
    print "| --- | --- | --- |" > out
    if (uses == 0) print "| none | none | none |" > out
    for (i = 1; i <= en; i++) {
      if (ekind[i] != "uses") continue
      print "| " safe(efrom[i]) " | " safe(edge_to[i]) " | " safe(eev[i]) " |" > out
    }
    print "" > out
    print "## Shared infrastructure" > out
    print "" > out
    print "| from | to | store | evidence |" > out
    print "| --- | --- | --- | --- |" > out
    if (shared == 0) print "| none | none | none | none |" > out
    for (i = 1; i <= en; i++) {
      if (ekind[i] != "shared-infrastructure") continue
      print "| " safe(efrom[i]) " | " safe(edge_to[i]) " | " safe(evia[i]) " | " safe(eev[i]) " |" > out
    }
    print "" > out
    print "## Findings" > out
    print "" > out
    print "| kind | count | evidence |" > out
    print "| --- | --- | --- |" > out
    if (fn == 0) print "| none | none | none |" > out
    for (i = 1; i <= fn; i++) {
      print "| " safe(fkind[i]) " | " fcount[i] " | " safe(fev[i]) " |" > out
    }
    print "" > out
    print "## Evidence" > out
    print "" > out
    print "| id | kind | technology | summary | evidence |" > out
    print "| --- | --- | --- | --- | --- |" > out
    for (i = 1; i <= cn; i++) {
      print "| " safe(cid[i]) " | " safe(ckind[i]) " | " safe(ctech[i]) " | " safe(csum[i]) " | " safe(cev[i]) " |" > out
    }
    close(out)
  }
  printf "containers: focal=%s deployables=%d stores=%d modules=%d edges=%d shared=%d unknown_technology=%d thin=%s dialect=%s excluded_tests=%d dirty_tracked_files=%d\n", focal, deployables + 0, stores + 0, modules + 0, en + 0, shared + 0, unknown + 0, thin, dialect, excluded + 0, dirty + 0
}
