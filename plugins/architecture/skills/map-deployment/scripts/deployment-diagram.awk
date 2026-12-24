function lab(s) { s = clean(s); gsub(/[`"'\\]/, "", s); gsub(/[\r\n]/, " ", s); gsub(/@/, "(at)", s); return s }
function kd(kind, detail,    d) { d = lab(detail); return lab(kind) (d == "" ? "" : " " d) }
function hostof(p) { return (p in host) ? host[p] : "" }
function alias(prefix, i, s,    a) { a = clean(s); gsub(/[^A-Za-z0-9_]/, "_", a); return prefix i "_" a }
function calias(p) { return alias("c", p, jget(held["placements", p], "container")) }
function nalias(prefix, n) { return alias(prefix, n, jget(held["nodes", n], "name")) }
function write_plantuml(   i, n, p, r, k, e, item, pit, nnet, nets, r_to, r_compute, net_alias, node_alias) {
  print "```plantuml" > md
  print "@startuml" > md
  print "!include <C4/C4_Deployment>" > md
  for (i = 1; i <= ne; i++) {
    e = env_name[i]
    if (env_filter != "" && e != env_filter) continue
    print "Deployment_Node(" alias("env", i, e) ", \"" lab(e) "\", \"environment\") {" > md
    for (n = 1; n <= nn; n++) {
      item = held["nodes", n]
      if (n_env[n] != e || n_compute[n]) continue
      net_alias[e SUBSEP jget(item, "name")] = nalias("n", n)
      node_alias[e SUBSEP jget(item, "id")] = nalias("n", n)
      print "  Deployment_Node(" nalias("n", n) ", \"" lab(jget(item, "name")) "\", \"" lab(jget(item, "kind")) "\", \"" lab(jget(item, "detail")) "\")" > md
    }
    for (n = 1; n <= nn; n++) {
      item = held["nodes", n]
      if (n_env[n] != e || !n_compute[n] || !((e SUBSEP n_id[n]) in hosts)) continue
      print "  Deployment_Node(" nalias("cn", n) ", \"" lab(jget(item, "name")) "\", \"compute\", \"" lab(jget(item, "detail")) "\") {" > md
      for (p = 1; p <= np; p++) {
        pit = held["placements", p]
        if (p_env[p] != e || hostof(p) != n_id[n]) continue
        drawn_p++
        print "    Container(" calias(p) ", \"" lab(jget(pit, "container")) "\", \"" lab(jget(pit, "image")) "\", \"replicas " lab(jget(pit, "replicas")) "\")" > md
      }
      print "  }" > md
    }
    for (p = 1; p <= np; p++) {
      item = held["placements", p]
      if (p_env[p] != e || hostof(p) != "") continue
      drawn_p++
      print "  Container(" calias(p) ", \"" lab(jget(item, "container")) "\", \"" lab(jget(item, "image")) "\", \"replicas " lab(jget(item, "replicas")) "\")" > md
    }
    print "}" > md
    for (r = 1; r <= nr; r++) {
      item = held["relationships", r]
      if (jget(item, "env") != e || !((e SUBSEP jget(item, "from")) in node_alias)) continue
      r_to = jget(item, "to"); r_compute = jget(item, "to_compute")
      for (p = 1; p <= np; p++) {
        if (p_env[p] == e && p_container[p] == r_to && hostof(p) == r_compute)
          print "Rel(" node_alias[e SUBSEP jget(item, "from")] ", " calias(p) ", \"" lab(jget(item, "label")) "\")" > md
      }
    }
    for (p = 1; p <= np; p++) {
      item = held["placements", p]
      if (jget(item, "env") != e) continue
      nnet = split(jget(item, "networks"), nets, ",")
      for (k = 1; k <= nnet; k++)
        if ((e SUBSEP nets[k]) in net_alias)
          print "Rel(" calias(p) ", " net_alias[e SUBSEP nets[k]] ", \"joins\")" > md
    }
  }
  print "@enduml" > md
  print "```" > md
  print "" > md
}
function write_likec4(   i, n, p, r, e, item, r_to, r_compute, node_alias, cpath) {
  print "```likec4" > md
  print "specification {" > md
  print "  element container" > md
  print "  deploymentNode environment" > md
  print "  deploymentNode node" > md
  print "}" > md
  print "model {" > md
  for (p = 1; p <= np; p++) {
    item = held["placements", p]
    if (env_filter != "" && jget(item, "env") != env_filter) continue
    print "  " calias(p) " = container \047" lab(jget(item, "container")) "\047 {" > md
    print "    technology \047" lab(jget(item, "image")) "\047" > md
    print "    description \047replicas " lab(jget(item, "replicas")) "\047" > md
    print "  }" > md
  }
  print "}" > md
  print "deployment {" > md
  for (i = 1; i <= ne; i++) {
    e = env_name[i]
    if (env_filter != "" && e != env_filter) continue
    print "  " alias("env", i, e) " = environment \047" lab(e) "\047 {" > md
    for (n = 1; n <= nn; n++) {
      item = held["nodes", n]
      if (n_env[n] != e || n_compute[n]) continue
      node_alias[e SUBSEP jget(item, "id")] = nalias("n", n)
      print "    " nalias("n", n) " = node \047" lab(jget(item, "name")) "\047 \047" kd(jget(item, "kind"), jget(item, "detail")) "\047" > md
    }
    for (n = 1; n <= nn; n++) {
      item = held["nodes", n]
      if (n_env[n] != e || !n_compute[n] || !((e SUBSEP n_id[n]) in hosts)) continue
      print "    " nalias("cn", n) " = node \047" lab(jget(item, "name")) "\047 \047" kd("compute", jget(item, "detail")) "\047 {" > md
      for (p = 1; p <= np; p++) {
        if (p_env[p] != e || hostof(p) != n_id[n]) continue
        drawn_p++
        cpath[p] = alias("env", i, e) "." nalias("cn", n) "." calias(p)
        print "      instanceOf " calias(p) > md
      }
      print "    }" > md
    }
    for (p = 1; p <= np; p++) {
      if (p_env[p] != e || hostof(p) != "") continue
      drawn_p++
      cpath[p] = alias("env", i, e) "." calias(p)
      print "    instanceOf " calias(p) > md
    }
    print "  }" > md
    for (r = 1; r <= nr; r++) {
      item = held["relationships", r]
      if (jget(item, "env") != e || !((e SUBSEP jget(item, "from")) in node_alias)) continue
      r_to = jget(item, "to"); r_compute = jget(item, "to_compute")
      for (p = 1; p <= np; p++) {
        if (p_env[p] == e && p_container[p] == r_to && hostof(p) == r_compute)
          print "  " alias("env", i, e) "." node_alias[e SUBSEP jget(item, "from")] " -> " cpath[p] " \047" lab(jget(item, "label")) "\047" > md
      }
    }
  }
  print "}" > md
  print "views {" > md
  for (i = 1; i <= ne; i++) {
    e = env_name[i]
    if (env_filter != "" && e != env_filter) continue
    print "  deployment view " alias("view", i, e) " {" > md
    print "    title \047" lab(e) "\047" > md
    print "    include " alias("env", i, e) ".**" > md
    print "  }" > md
  }
  print "}" > md
  print "```" > md
  print "" > md
}
