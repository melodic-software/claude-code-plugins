function jesc(s) { if (redact_secret_value(s)) s = "[redacted]"; gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
function node_row(e, kind, id, name, detail, ev) {
  printf "{\"id\":\"%s\",\"env\":\"%s\",\"tool\":\"%s\",\"kind\":\"%s\",\"name\":\"%s\",\"detail\":\"%s\",\"evidence\":\"%s\"}\n", \
    jesc(id), jesc(e), tool, kind, jesc(name), jesc(detail), jesc(ev) >> nodes
}
function param_row(e, c, k, v, red, ev) {
  printf "{\"parameter\":\"%s\",\"env\":\"%s\",\"tool\":\"%s\",\"container\":\"%s\",\"value\":\"%s\",\"redacted\":\"%s\",\"evidence\":\"%s\"}\n", \
    jesc(k), jesc(e), tool, jesc(c), jesc(red == "yes" ? "" : v), red, jesc(ev) >> params
}
function place_row(e, c, node_name, compute, img, reps, ports, nets, ev) {
  printf "{\"container\":\"%s\",\"env\":\"%s\",\"tool\":\"%s\",\"node\":\"%s\",\"compute\":\"%s\",\"image\":\"%s\",\"replicas\":\"%s\",\"ports\":\"%s\",\"networks\":\"%s\",\"evidence\":\"%s\"}\n", \
    jesc(c), jesc(e), tool, jesc(node_name), jesc(compute), jesc(img), jesc(reps), jesc(ports), jesc(nets), jesc(ev) >> places
}
function env_row(e, ev) {
  printf "{\"environment\":\"%s\",\"tool\":\"%s\",\"evidence\":\"%s\"}\n", jesc(e), tool, jesc(ev) >> envs
}
