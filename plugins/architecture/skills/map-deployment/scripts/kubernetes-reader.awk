function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
function jesc(s) { if (redact_secret_value(s)) s = "[redacted]"; gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
function after_colon(s) { return trim(substr(s, index(s, ":") + 1)) }
function remember_env(e) { if (e != "" && !(e in seen_env)) { seen_env[e] = 1; env_list[++env_n] = e } }
function env_for(ns, path,    n, parts) {
  if (ns != "") return ns
  n = split(path, parts, "/")
  if (n >= 2) return parts[n - 1]
  return "default"
}
function ind(s) { match(s, /^ */); return RLENGTH }
function is_workload() { return kind == "Deployment" || kind == "StatefulSet" || kind == "DaemonSet" }
function is_batch() { return kind == "CronJob" || kind == "Job" }
function add_line(list, item) { return (list == "" ? item : list "\n" item) }
function flush(    e, key, n, pairs, i) {
  if (kind == "" || meta == "") return
  if (is_batch()) { note_unmapped("kubernetes", kind, path); return }
  e = env_for(ns, path)
  remember_env(e)
  evidence[e] = path
  key = e SUBSEP meta
  if (is_workload()) {
    if (cname == "" && emitted == 0) cname = meta
    if (cname != "") emit_container(e)
    wl_list[++wl_cnt] = key
    n = split(pod_pairs, pairs, "\n")
    for (i = 1; i <= n; i++) if (pairs[i] != "") pod_has[key SUBSEP pairs[i]] = 1
  } else if (kind == "Service") {
    printf "{\"id\":\"%s\",\"env\":\"%s\",\"tool\":\"kubernetes\",\"kind\":\"network\",\"name\":\"%s\",\"detail\":\"%s\",\"evidence\":\"%s\"}\n", \
      jesc(e "/svc-" meta), jesc(e), jesc(meta), jesc(sport), jesc(path) >> nodes
    node_seen[e SUBSEP "network" SUBSEP meta] = sport
    svc_port[key] = sport
    svc_list[++svc_cnt] = key
    svc_sel[key] = sel
    svc_path[key] = path
  } else if (kind == "Ingress") {
    printf "{\"id\":\"%s\",\"env\":\"%s\",\"tool\":\"kubernetes\",\"kind\":\"ingress\",\"name\":\"%s\",\"detail\":\"%s\",\"evidence\":\"%s\"}\n", \
      jesc(e "/ing-" meta), jesc(e), jesc(meta), jesc(host), jesc(path) >> nodes
    node_seen[e SUBSEP "ingress" SUBSEP meta] = host
    ing_host[key] = host
    ing_list[++ing_cnt] = key
    ing_be[key] = backends
    ing_path[key] = path
  }
}
function emit_container(e,    img, reps, wl) {
    emitted++
    img = cimage
    reps = replicas
    if (reps == "") reps = "undeclared"
    wl = (meta != "" ? meta : cname)
    if (emitted == 1)
      printf "{\"id\":\"%s\",\"env\":\"%s\",\"tool\":\"kubernetes\",\"kind\":\"compute\",\"name\":\"%s\",\"detail\":\"%s\",\"evidence\":\"%s\"}\n", \
        jesc(e "/wl-" wl), jesc(e), jesc(wl), jesc(kind), jesc(path) >> nodes
    printf "{\"container\":\"%s\",\"env\":\"%s\",\"tool\":\"kubernetes\",\"node\":\"%s\",\"compute\":\"%s\",\"image\":\"%s\",\"replicas\":\"%s\",\"ports\":\"%s\",\"networks\":\"%s\",\"evidence\":\"%s\"}\n", \
      jesc(cname), jesc(e), jesc(e), jesc(e "/wl-" wl), jesc(img), jesc(reps), jesc(cports), jesc(e), jesc(path) >> places
    placed[e SUBSEP cname] = 1
    if (cports != "") portjoin[e SUBSEP cname] = cports
    image[e SUBSEP cname] = img
    replica_of[e SUBSEP cname] = reps
    wl_c[e, wl, ++wl_cn[e, wl]] = cname
}
function selects(skey, wkey,    n, pairs, i) {
  if (svc_sel[skey] == "") return 0
  n = split(svc_sel[skey], pairs, "\n")
  for (i = 1; i <= n; i++) if (!((wkey SUBSEP pairs[i]) in pod_has)) return 0
  return 1
}
function emit_edge(from, label, evid, wkey,    wp, i) {
  split(wkey, wp, SUBSEP)
  for (i = 1; i <= wl_cn[wp[1], wp[2]]; i++)
    printf "{\"from\":\"%s\",\"to\":\"%s\",\"to_compute\":\"%s\",\"env\":\"%s\",\"tool\":\"kubernetes\",\"label\":\"%s\",\"evidence\":\"%s\"}\n", \
      jesc(from), jesc(wl_c[wp[1], wp[2], i]), jesc(wp[1] "/wl-" wp[2]), jesc(wp[1]), jesc(label), jesc(evid) >> edges
}
function emit_edges(    s, w, g, b, n, be, sp, ip, wp, skey, disp) {
  for (s = 1; s <= svc_cnt; s++) for (w = 1; w <= wl_cnt; w++) {
    split(svc_list[s], sp, SUBSEP); split(wl_list[w], wp, SUBSEP)
    if (sp[1] != wp[1] || !selects(svc_list[s], wl_list[w])) continue
    disp = svc_sel[svc_list[s]]; gsub(/\n/, ",", disp)
    emit_edge(sp[1] "/svc-" sp[2], "selects " disp, svc_path[svc_list[s]], wl_list[w])
  }
  for (g = 1; g <= ing_cnt; g++) {
    split(ing_list[g], ip, SUBSEP)
    n = split(ing_be[ing_list[g]], be, "\n")
    for (b = 1; b <= n; b++) {
      if (be[b] == "" || (g SUBSEP be[b]) in be_done) continue
      be_done[g SUBSEP be[b]] = 1
      skey = ip[1] SUBSEP be[b]
      if (!(skey in svc_sel)) continue
      for (w = 1; w <= wl_cnt; w++) {
        split(wl_list[w], wp, SUBSEP)
        if (wp[1] == ip[1] && selects(skey, wl_list[w]))
          emit_edge(ip[1] "/ing-" ip[2], "routes " (ing_host[ing_list[g]] != "" ? ing_host[ing_list[g]] : be[b]), ing_path[ing_list[g]], wl_list[w])
      }
    }
  }
}
function put_param(val, red,    e, pk) {
  e = env_for(ns, path)
  printf "{\"parameter\":\"%s\",\"env\":\"%s\",\"tool\":\"kubernetes\",\"container\":\"%s\",\"value\":\"%s\",\"redacted\":\"%s\",\"evidence\":\"%s\"}\n", \
    jesc(ek), jesc(e), jesc(cname), jesc(red == "yes" ? "" : val), red, jesc(path) >> params
  pk = e SUBSEP cname SUBSEP ek
  if (red == "yes") secret_val[pk] = val
  else plain_val[pk] = val
  param_seen[pk] = 1
  ek = ""
}
function reset_resource() {
  kind = ""; meta = ""; ns = ""; replicas = ""; cname = ""; cimage = ""; cports = ""; sport = ""; host = ""
  in_meta = 0; in_c = 0; in_env = 0; ek = ""; cind = -1; emitted = 0
  blk = ""; blk_ind = 0; in_isvc = 0; no_pod = 0; pod_pairs = ""; sel = ""; backends = ""
}
BEGIN { reset_resource(); path = "" }
{
  raw = $0
  sub(/\r$/, "", raw)
  if (raw ~ /^-- MAPDEP FILE /) {
    flush()
    path = trim(substr(raw, 15))
    reset_resource()
    next
  }
  if (raw ~ /^---[[:space:]]*$/) { flush(); reset_resource(); next }
  if (raw ~ /\t/ || (index(raw, "{{") > 0 && raw ~ /^[[:space:]-]*(name|image|namespace|replicas|kind):/)) { bad = 1; next }
  if (blk != "") {
    if (raw ~ /^[[:space:]]*(#.*)?$/) next
    if (ind(raw) > blk_ind) {
      if (blk != "skip" && raw ~ /:/) {
        v = trim(raw)
        k = v; sub(/:.*/, "", k)
        sub(/^[^:]*:[[:space:]]*/, "", v); gsub(/^["']|["']$/, "", v)
        if (blk == "pod") pod_pairs = add_line(pod_pairs, k "=" v)
        else sel = add_line(sel, k "=" v)
      }
      next
    }
    blk = ""
  }
  if (raw ~ /^[[:space:]]+labels:[[:space:]]*$/) { blk = (!in_meta && !no_pod) ? "pod" : "skip"; blk_ind = ind(raw); next }
  if (raw ~ /^[[:space:]]+selector:[[:space:]]*$/) { blk = "sel"; blk_ind = ind(raw); next }
  if (raw ~ /volumeClaimTemplates:/) { no_pod = 1; next }
  if (raw ~ /^[[:space:]]+service:[[:space:]]*$/) { in_isvc = 1; next }
  if (in_isvc && raw ~ /^[[:space:]]+name:[[:space:]]*/) {
    backends = add_line(backends, after_colon(raw)); in_isvc = 0; next
  }
  if (raw ~ /^[[:space:]]+serviceName:[[:space:]]*/) {
    backends = add_line(backends, after_colon(raw)); next
  }
  if (raw ~ /^kind:[[:space:]]*/) { kind = trim(substr(raw, 6)); next }
  if (raw ~ /^metadata:[[:space:]]*$/) { in_meta = 1; next }
  if (raw ~ /^spec:[[:space:]]*$/) { in_meta = 0; next }
  if (in_meta && raw ~ /^[[:space:]]+name:[[:space:]]*/) { meta = after_colon(raw); next }
  if (in_meta && raw ~ /^[[:space:]]+namespace:[[:space:]]*/) { ns = after_colon(raw); next }
  if (raw ~ /^[[:space:]]+replicas:[[:space:]]*[0-9]+[[:space:]]*$/ && replicas == "") {
    replicas = raw; sub(/.*replicas:[[:space:]]*/, "", replicas); replicas = trim(replicas); next
  }
  if (raw ~ /containers:[[:space:]]*$/) { in_c = !is_batch(); next }
  if (in_c && raw ~ /^[[:space:]]+-[[:space:]]*name:/) {
    match(raw, /^[[:space:]]+/)
    if (cind < 0 || RLENGTH == cind) {
      cind = RLENGTH
      if (cname != "" && is_workload()) emit_container(env_for(ns, path))
      cname = after_colon(raw); cimage = ""; cports = ""; in_env = 0; ek = ""; next
    }
  }
  if (in_c && raw ~ /containerPort:[[:space:]]*[0-9]+/) {
    v = raw; sub(/.*containerPort:[[:space:]]*/, "", v); v = trim(v)
    cports = (cports == "" ? v : cports "," v); next
  }
  if (in_env && raw ~ /name:[[:space:]]*/) {
    ek = after_colon(raw); next
  }
  if (in_c && raw ~ /^[[:space:]]+image:[[:space:]]*/) {
    cimage = after_colon(raw); gsub(/^["']|["']$/, "", cimage); next
  }
  if (in_c && raw ~ /env:[[:space:]]*$/) { in_env = 1; next }
  if (in_env && ek != "" && raw ~ /^[[:space:]]+valueFrom:/) {
    put_param("valueFrom", "yes")
    next
  }
  if (in_env && ek != "" && raw ~ /^[[:space:]]+value:[[:space:]]*/) {
    val = after_colon(raw)
    gsub(/^["']|["']$/, "", val)
    put_param(val, redact_secret(ek, val) ? "yes" : "no")
    next
  }
  if (kind == "Service" && raw ~ /^[[:space:]]+port:[[:space:]]*[0-9]+/) {
    sport = raw; sub(/.*port:[[:space:]]*/, "", sport); sport = trim(sport); next
  }
  if (kind == "Ingress" && raw ~ /host:[[:space:]]*/) {
    host = after_colon(raw); next
  }
}
END {
  if (bad) { printf "kubernetes-unreadable\n" > flag; exit 0 }
  flush()
  emit_edges()
  for (e in seen_env)
    printf "{\"environment\":\"%s\",\"tool\":\"kubernetes\",\"evidence\":\"%s\"}\n", jesc(e), jesc(evidence[e]) >> envs
  diff_environments("kubernetes")
}
