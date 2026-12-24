function safe(s) {
  gsub(/\\/, "/", s)
  gsub(/"/, "'", s)
  gsub(/`/, "'", s)
  gsub(/\t/, " ", s)
  gsub(/\r/, " ", s)
  gsub(/\n/, " ", s)
  return s
}
function trim(s) {
  gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
  return s
}
function drop_last(s, sep,   n, segs, i, out) {
  n = split(s, segs, sep)
  if (n <= 1) return s
  out = segs[1]
  for (i = 2; i < n; i++) out = out sep segs[i]
  return out
}
function parent_dir(p) {
  return index(p, "/") ? drop_last(p, "/") : "."
}
function directory_of(path) {
  return parent_dir(drop_last(path, "/"))
}
function namespace_of(id) {
  return drop_last(ns[id] != "" ? ns[id] : name[id], ".")
}
function consider_segment(seg,   low, L) {
  low = tolower(seg)
  if (!(low in layer_by_lower)) return
  L = layer_by_lower[low]
  if (length(L) > bestlen) { best = L; bestlen = length(L) }
}
function segments_of(text, sep,   n, parts, i) {
  if (text == "") return
  n = split(text, parts, sep)
  for (i = 1; i <= n; i++) consider_segment(parts[i])
}
function layer_of(id,   explicit) {
  best = ""
  bestlen = -1
  explicit = layer_field[id]
  if (explicit != "" && (explicit in layer_index)) return explicit
  segments_of(path[id], "/")
  segments_of(name[id], ".")
  segments_of(ns[id], ".")
  if (best != "") return best
  return "undeclared"
}
function parent_group(g) {
  if (groupby == "layer") return g
  if (groupby == "namespace") return drop_last(g, ".")
  return parent_dir(g)
}
function sort_ids(arr, n,   i, j, t) {
  for (i = 1; i <= n; i++)
    for (j = i + 1; j <= n; j++)
      if (name[arr[j]] < name[arr[i]] || (name[arr[j]] == name[arr[i]] && arr[j] < arr[i])) {
        t = arr[i]; arr[i] = arr[j]; arr[j] = t
      }
}
function is_violation(from, to,   lf, lt) {
  if (nlayers == 0) return 0
  lf = layer_of(from)
  lt = layer_of(to)
  if (!(lf in layer_index) || !(lt in layer_index)) return 0
  return layer_index[lf] > layer_index[lt]
}
function name_of_to(i) {
  if (edge_to[i] in name) return name[edge_to[i]]
  return edge_to[i]
}
BEGIN {
  nlayers = 0
  rawn = split(layers, rawlayers, ",")
  for (i = 1; i <= rawn; i++) {
    rawlayers[i] = trim(rawlayers[i])
    if (rawlayers[i] == "") continue
    nlayers++
    layer_list[nlayers] = rawlayers[i]
    layer_index[rawlayers[i]] = nlayers
    layer_by_lower[tolower(rawlayers[i])] = rawlayers[i]
  }
  nn = 0
  ne = 0
}
/^[[:space:]]*\{"id":/ {
  id = unquote(field($0, "id"))
  if (id == "") next
  nn++
  nid[nn] = id
  name[id] = unquote(field($0, "name"))
  if (name[id] == "") name[id] = id
  path[id] = unquote(field($0, "path"))
  eco[id] = unquote(field($0, "ecosystem"))
  if (eco[id] == "") eco[id] = "unknown"
  nkind[id] = unquote(field($0, "kind"))
  ns[id] = unquote(field($0, "namespace"))
  if (unquote(field($0, "test")) == "yes") is_test[id] = 1
  layer_field[id] = unquote(field($0, "layer"))
  if (nkind[id] == "project") is_project[id] = 1
  next
}
/^[[:space:]]*\{"from":/ {
  ne++
  efrom[ne] = unquote(field($0, "from"))
  edge_to[ne] = unquote(field($0, "to"))
  ekind[ne] = unquote(field($0, "kind"))
  estatus[ne] = unquote(field($0, "status"))
  eevidence[ne] = unquote(field($0, "evidence"))
  next
}
