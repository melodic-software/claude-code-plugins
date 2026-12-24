function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
function ind(s,    i) { i = 1; while (substr(s, i, 1) == " ") i++; return i - 1 }
function jesc(s) { if (redact_secret_value(s)) s = "[redacted]"; gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
function unq(s) { gsub(/^["']|["']$/, "", s); return s }
function list_item(s) { sub(/^-[[:space:]]*/, "", s); return unq(s) }
function remember_env(e) { if (!(e in seen_env)) { seen_env[e] = 1; env_list[++env_n] = e } }
function emit_place(env, svc,    nets, img, reps, ports) {
  nets = netjoin[env SUBSEP svc]
  if (nets == "") nets = "default"
  img = image[env SUBSEP svc]
  reps = replicas[env SUBSEP svc]
  if (reps == "") reps = "undeclared"
  ports = portjoin[env SUBSEP svc]
  placed[env SUBSEP svc] = 1
  printf "{\"container\":\"%s\",\"env\":\"%s\",\"tool\":\"compose\",\"node\":\"%s\",\"compute\":\"%s\",\"image\":\"%s\",\"replicas\":\"%s\",\"ports\":\"%s\",\"networks\":\"%s\",\"evidence\":\"%s\"}\n", \
    jesc(svc), jesc(env), jesc(nets), jesc(env "/" svc), jesc(img), jesc(reps), jesc(ports), jesc(nets), jesc(evidence[env]) >> places
  printf "{\"id\":\"%s\",\"env\":\"%s\",\"tool\":\"compose\",\"kind\":\"compute\",\"name\":\"%s\",\"detail\":\"%s\",\"evidence\":\"%s\"}\n", \
    jesc(env "/" svc), jesc(env), jesc(svc), jesc(img), jesc(evidence[env]) >> nodes
}
function note_svc(e, s) { if (!((e SUBSEP s) in svc_seen)) { svc_seen[e SUBSEP s] = 1; svc_list[++svc_n] = e SUBSEP s } }
function append_unique(map, k, v) {
  if ((k SUBSEP v) in uniq) return
  uniq[k SUBSEP v] = 1
  map[k] = (map[k] == "" ? v : map[k] "," v)
}
BEGIN { env = ""; path = ""; badmsg = "" }
{
  raw = $0
  sub(/\r$/, "", raw)
  if (raw ~ /^-- MAPDEP FILE /) {
    split(substr(raw, 15), bits, " ")
    path = bits[1]
    env = bits[2]
    remember_env(env)
    if (env in evidence) evidence[env] = evidence[env] ", " path
    else evidence[env] = path
    section = ""
    svc = ""
    key = ""
    next
  }
  if (raw ~ /\t/ || (index(raw, "{{") > 0 && raw ~ /^[[:space:]-]*(name|image|namespace|replicas|kind):/)) { if (badmsg == "") badmsg = "compose-unreadable"; next }
  if (raw ~ /^[ ]*#/) next
  line = raw
  sub(/[ ]+#.*$/, "", line)
  content = trim(line)
  if (content == "") next
  if (content ~ /(^|[[:space:]:])!(reset|override)([[:space:]]|$)/) { if (badmsg == "") badmsg = "compose-not-mergeable:" path; next }
  nind = ind(line)
  if (nind == 0) {
    svc = ""
    if (content == "services:") { section = "services"; key = "" }
    else if (content == "networks:") { section = "networks"; key = "" }
    else { section = ""; key = "" }
    next
  }
  if (section == "services" && nind == 2 && content ~ /:$/ && content !~ /^-/) {
    svc = content
    sub(/:$/, "", svc)
    note_svc(env, svc)
    key = ""
    next
  }
  if (section == "services" && svc != "" && nind == 4 && content !~ /^-/) {
    if (content ~ /^image:/) {
      v = content
      sub(/^image:[[:space:]]*/, "", v)
      image[env SUBSEP svc] = unq(v)
      key = ""
    } else if (content ~ /^ports:/) key = "ports"
    else if (content ~ /^networks:/) key = "networks"
    else if (content ~ /^environment:/) key = "environment"
    else if (content ~ /^deploy:/) key = "deploy"
    else key = ""
    next
  }
  if (section == "services" && key == "ports" && content ~ /^-/) {
    v = list_item(content)
    append_unique(portjoin, env SUBSEP svc, v)
    next
  }
  if (section == "services" && key == "networks" && content ~ /^-/) {
    v = list_item(content)
    append_unique(netjoin, env SUBSEP svc, v)
    net_decl[env SUBSEP v] = 1
    next
  }
  if (section == "services" && key == "environment") {
    k = ""
    val = ""
    if (content ~ /^-/) {
      v = list_item(content)
      split(v, kv, "=")
      k = kv[1]
      val = substr(v, length(k) + 2)
    } else if (content ~ /:/) {
      k = content
      sub(/:.*/, "", k)
      val = content
      sub(/^[^:]+:[[:space:]]*/, "", val)
      val = unq(val)
    }
    if (k != "") {
      pk = env SUBSEP svc SUBSEP k
      if (!(pk in param_seen)) param_list[++param_n] = pk
      param_seen[pk] = 1
      param_path[pk] = path
      delete secret_val[pk]
      delete plain_val[pk]
      if (redact_secret(k, val)) secret_val[pk] = val
      else plain_val[pk] = val
    }
    next
  }
  if (section == "services" && key == "deploy" && content ~ /^replicas:/) {
    v = content
    sub(/^replicas:[[:space:]]*/, "", v)
    replicas[env SUBSEP svc] = v
    next
  }
  if (section == "networks" && nind == 2 && content ~ /:$/) {
    net = content
    sub(/:$/, "", net)
    net_decl[env SUBSEP net] = 1
    if (!((env SUBSEP net) in net_exp)) net_exp[env SUBSEP net] = "published"
    next
  }
  if (section == "networks" && content ~ /^internal:[[:space:]]*true/) {
    net_exp[env SUBSEP net] = "internal"
  } else if (section == "networks" && content ~ /^internal:[[:space:]]*false/) {
    net_exp[env SUBSEP net] = "published"
  }
}
END {
  if (badmsg != "") { print badmsg > flag; exit 0 }
  for (i = 1; i <= svc_n; i++) {
    split(svc_list[i], sp, SUBSEP)
    emit_place(sp[1], sp[2])
  }
  for (i = 1; i <= param_n; i++) {
    pk = param_list[i]
    split(pk, sp, SUBSEP)
    red = (pk in secret_val) ? "yes" : "no"
    printf "{\"parameter\":\"%s\",\"env\":\"%s\",\"tool\":\"compose\",\"container\":\"%s\",\"value\":\"%s\",\"redacted\":\"%s\",\"evidence\":\"%s\"}\n", \
      jesc(sp[3]), jesc(sp[1]), jesc(sp[2]), jesc(red == "yes" ? "" : plain_val[pk]), red, jesc(param_path[pk]) >> params
  }
  for (e in seen_env) {
    printf "{\"environment\":\"%s\",\"tool\":\"compose\",\"evidence\":\"%s\"}\n", jesc(e), jesc(evidence[e]) >> envs
    for (nk in net_decl) {
      split(nk, np, SUBSEP)
      if (np[1] != e) continue
      exposure = net_exp[e SUBSEP np[2]]
      if (exposure == "") exposure = "published"
      printf "{\"id\":\"%s\",\"env\":\"%s\",\"tool\":\"compose\",\"kind\":\"network\",\"name\":\"%s\",\"detail\":\"%s\",\"evidence\":\"%s\"}\n", \
        jesc(e "/" np[2]), jesc(e), jesc(np[2]), jesc(exposure), jesc(evidence[e]) >> nodes
      node_seen[e SUBSEP "network" SUBSEP np[2]] = exposure
    }
  }
  for (i = 1; i <= env_n; i++) for (j = i + 1; j <= env_n; j++) {
    a = env_list[i]; b = env_list[j]
    if (a > b) { t = a; a = b; b = t }
    for (sk in image) {
      split(sk, sp, SUBSEP)
      if (sp[1] != a && sp[1] != b) continue
      c = sp[2]
      if ((a SUBSEP c) in image && !((b SUBSEP c) in image))
        emit_diff("removed", a, b, "compose", c, "present only in " a)
      else if ((b SUBSEP c) in image && !((a SUBSEP c) in image))
        emit_diff("added", a, b, "compose", c, "present only in " b)
      else if ((a SUBSEP c) in image && (b SUBSEP c) in image && image[a SUBSEP c] != image[b SUBSEP c])
        emit_diff("image", a, b, "compose", c, image[a SUBSEP c] " -> " image[b SUBSEP c])
    }
    for (sk in replicas) {
      split(sk, sp, SUBSEP)
      c = sp[2]
      if ((a SUBSEP c) in replicas && (b SUBSEP c) in replicas && replicas[a SUBSEP c] != replicas[b SUBSEP c])
        emit_diff("replicas", a, b, "compose", c, replicas[a SUBSEP c] " -> " replicas[b SUBSEP c])
    }
    param_port_diffs(a, b, "compose")
    node_diffs(a, b, "compose")
  }
}
