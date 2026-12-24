function die(msg) { printf "render-data.sh: %s\n", msg > "/dev/stderr"; exit 1 }
function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
function field(line, key,    re, rest, i) {
  re = "\"" key "\":"
  i = index(line, re)
  if (i == 0) return ""
  rest = substr(line, i + length(re))
  sub(/^[[:space:]]*/, "", rest)
  if (substr(rest, 1, 1) != "\"") return ""
  rest = substr(rest, 2)
  i = index(rest, "\"")
  if (i == 0) return ""
  return substr(rest, 1, i - 1)
}
function unesc(s) {
  gsub(/\\"/, "\"", s)
  gsub(/\\\\/, "\\", s)
  return s
}
function jget(line, key) { return unesc(field(line, key)) }
function safe(s) {
  gsub(/"/, "'", s)
  gsub(/\|/, "/", s)
  return s
}
function take_array(first, key, prefix,    line, item) {
  nkey = 0
  line = trim(first)
  if (line == "\"" key "\": []" || line == "\"" key "\": [],") return
  if (line != "\"" key "\": [") die(key " is not one object per line or []")
  while ((getline line) > 0) {
    item = trim(line)
    if (item == "]" || item == "],") return
    sub(/,$/, "", item)
    if (index(item, prefix) != 1) die(key " line is not one " prefix " object")
    nkey++
    held[key, nkey] = item
    count[key]++
    idx[key, count[key]] = nkey
  }
  die(key " array was not closed")
}
function read_record(   line, t) {
  if ((getline line) <= 0) die("empty record")
  if (trim(line) != "{") die("record does not start with an object")
  if ((getline line) <= 0) die("missing schema_version")
  if (trim(line) != "\"schema_version\": 1,") die("not schema_version 1")
  while ((getline line) > 0) {
    t = trim(line)
    if (t == "}") break
    if (t ~ /^"generated_on":/) generated = jget(t, "generated_on")
    else if (t ~ /^"subject":/) subject = jget(t, "subject")
    else if (t ~ /^"status":/) status = jget(t, "status")
    else if (t ~ /^"reason":/) reason = jget(t, "reason")
    else if (t ~ /^"source_tier":/) tier = jget(t, "source_tier")
    else if (t ~ /^"source_tool":/) tool = jget(t, "source_tool")
    else if (t ~ /^"mechanisms":/) take_array(t, "mechanisms", "{\"name\":")
    else if (t ~ /^"modules":/) take_array(t, "modules", "{\"id\":")
    else if (t ~ /^"entities":/) take_array(t, "entities", "{\"id\":")
    else if (t ~ /^"attributes":/) take_array(t, "attributes", "{\"entity\":")
    else if (t ~ /^"relationships":/) take_array(t, "relationships", "{\"from\":")
    else if (t ~ /^"mismatches":/) take_array(t, "mismatches", "{\"kind\":")
    else if (t ~ /^"[a-z_]+": \[$/) die("unknown array " t)
  }
  if (status != "drawn" && status != "refused") die("status is missing")
}
function index_modules(   i, j, item, tmp) {
  nm = count["modules"] + 0
  for (i = 1; i <= nm; i++) {
    item = held["modules", idx["modules", i]]
    mid[i] = jget(item, "id")
  }
  for (i = 1; i <= nm; i++) for (j = i + 1; j <= nm; j++) if (mid[j] < mid[i]) { tmp = mid[i]; mid[i] = mid[j]; mid[j] = tmp }
}
function index_entities(   i, item) {
  ne = count["entities"] + 0
  for (i = 1; i <= ne; i++) {
    item = held["entities", idx["entities", i]]
    eid[i] = jget(item, "id")
    ename[i] = jget(item, "name")
    emod[i] = jget(item, "module")
    eev[i] = jget(item, "evidence")
    name_of[eid[i]] = ename[i]
  }
}
function index_attributes(   i, item) {
  na = count["attributes"] + 0
  for (i = 1; i <= na; i++) {
    item = held["attributes", idx["attributes", i]]
    aent[i] = jget(item, "entity")
    aname[i] = jget(item, "name")
    atype[i] = jget(item, "type")
    isnull[i] = jget(item, "nullable")
    apk[i] = jget(item, "pk")
    afk[i] = jget(item, "fk")
    aev[i] = jget(item, "evidence")
  }
}
function index_relationships(   i, item) {
  nr = count["relationships"] + 0
  for (i = 1; i <= nr; i++) {
    item = held["relationships", idx["relationships", i]]
    rfrom[i] = jget(item, "from")
    rel_to[i] = jget(item, "to")
    rcard[i] = jget(item, "cardinality")
    rcols[i] = jget(item, "columns")
    rref[i] = jget(item, "references")
    ropt[i] = jget(item, "optional")
    rev[i] = jget(item, "evidence")
  }
}
