function trim(s) { gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", s); return s }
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
  node_row(S_env[sc], "compute", id, name, type, ev)
}

function node(sc, id, type, name, ev) {
  emit_node(sc, id, type, name, ev)
  note_compute(S_env[sc], id, type)
}

function param(sc, c, k, v, sec, ev,    e, red, pk) {
  e = S_env[sc]
  red = (sec || redact_secret(k, v)) ? "yes" : "no"
  param_row(e, c, k, v, red, ev)
  pk = e SUBSEP c SUBSEP k
  param_seen[pk] = 1
  if (red == "yes") secret_val[pk] = v
  else plain_val[pk] = v
}

function place(sc, c, img, reps, ports, compute, ev,    e) {
  e = S_env[sc]
  place_row(e, c, compute != "" ? compute : e, compute, img, reps, ports, "", ev)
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
    env_row(env_list[i], env_ev[env_list[i]])
  diff_environments(tool)
}
