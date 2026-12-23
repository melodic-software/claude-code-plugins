function trim(s) { gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", s); return s }
function jesc(s) { if (redact_secret_value(s)) s = "[redacted]"; gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
function dirof(p) { if (sub(/\/[^\/]*$/, "", p)) return p; return "." }
function base(p) { sub(/.*\//, "", p); return p }
function dir_env(t,    d) { d = dirof(t); return d == "." ? "default" : base(d) }
function fail(reason) { print reason > flag; failed = 1; exit 0 }
function unresolved(raw) { RES_OK = 0; return "unresolved:" raw }

function join(d, rel,    t, nseg, seg, j, out, depth) {
  t = (d == "." ? rel : d "/" rel)
  nseg = split(t, seg, "/"); out = ""; depth = 0
  for (j = 1; j <= nseg; j++) {
    if (seg[j] == "" || seg[j] == ".") continue
    if (seg[j] == "..") { if (depth == 0) return ""; sub(/\/?[^\/]*$/, "", out); depth--; continue }
    out = (out == "" ? seg[j] : out "/" seg[j]); depth++
  }
  return out == "" ? "." : out
}

{
  if (FNR == 1) {
    f = FILENAME
    sub(/^\.\//, "", f)
    files[++nfiles] = f
  }
  src[f] = src[f] $0 "\n"
}

function emit_node(sc, id, type, name, ev) {
  printf "{\"id\":\"%s\",\"env\":\"%s\",\"tool\":\"%s\",\"kind\":\"compute\",\"name\":\"%s\",\"detail\":\"%s\",\"evidence\":\"%s\"}\n", \
    jesc(id), jesc(S_env[sc]), tool, jesc(name), jesc(type), jesc(ev) >> nodes
}

function node(sc, id, type, name, ev) {
  emit_node(sc, id, type, name, ev)
  note_compute(S_env[sc], id, type)
}

function param(sc, c, k, v, sec, ev,    e, red, pk) {
  e = S_env[sc]
  red = (sec || redact_secret(k, v)) ? "yes" : "no"
  printf "{\"parameter\":\"%s\",\"env\":\"%s\",\"tool\":\"%s\",\"container\":\"%s\",\"value\":\"%s\",\"redacted\":\"%s\",\"evidence\":\"%s\"}\n", \
    jesc(k), jesc(e), tool, jesc(c), jesc(red == "yes" ? "" : v), red, jesc(ev) >> params
  pk = e SUBSEP c SUBSEP k
  param_seen[pk] = 1
  if (red == "yes") secret_val[pk] = v
  else plain_val[pk] = v
}

function place(sc, c, img, reps, ports, compute, ev,    e) {
  e = S_env[sc]
  printf "{\"container\":\"%s\",\"env\":\"%s\",\"tool\":\"%s\",\"node\":\"%s\",\"compute\":\"%s\",\"image\":\"%s\",\"replicas\":\"%s\",\"ports\":\"%s\",\"networks\":\"\",\"evidence\":\"%s\"}\n", \
    jesc(c), jesc(e), tool, jesc(compute != "" ? compute : e), jesc(compute), jesc(img), jesc(reps), jesc(ports), jesc(ev) >> places
  placed[e SUBSEP c] = 1
  image[e SUBSEP c] = img
  replica_of[e SUBSEP c] = reps
  if (ports != "") portjoin[e SUBSEP c] = ports
}

function add_env(e, ev) {
  if (!(e in env_seen)) { env_seen[e] = 1; env_list[++env_n] = e; env_ev[e] = ev }
  else if (index(", " env_ev[e] ", ", ", " ev ", ") == 0) env_ev[e] = env_ev[e] ", " ev
}

function finish(    i) {
  for (i = 1; i <= env_n; i++)
    printf "{\"environment\":\"%s\",\"tool\":\"%s\",\"evidence\":\"%s\"}\n", jesc(env_list[i]), tool, jesc(env_ev[env_list[i]]) >> envs
  diff_environments(tool)
}
