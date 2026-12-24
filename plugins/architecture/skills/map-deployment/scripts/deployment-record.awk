function die(msg) { printf "render-deployment.sh: %s\n", msg > "/dev/stderr"; exit 1 }
function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
function clean(s) { return redact_secret_value(s) ? "[redacted]" : s }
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
function jget(line, key,    s) { s = field(line, key); gsub(/\\"/, "\"", s); gsub(/\\\\/, "\\", s); return s }
function safe(s) { s = clean(s); gsub(/"/, "'", s); gsub(/\|/, "/", s); gsub(/`/, "'", s); gsub(/[\r\n]/, " ", s); return s }
function take_array(first, key, prefix,    line, item) {
  line = trim(first)
  if (line == "\"" key "\": []" || line == "\"" key "\": [],") return
  if (line != "\"" key "\": [") die(key " is not one object per line or []")
  while ((getline line) > 0) {
    item = trim(line)
    if (item == "]" || item == "],") return
    sub(/,$/, "", item)
    if (index(item, prefix) != 1) die(key " line is not one " prefix " object")
    count[key]++
    held[key, count[key]] = item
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
    else if (t ~ /^"tools":/) take_array(t, "tools", "{\"name\":")
    else if (t ~ /^"environments":/) take_array(t, "environments", "{\"environment\":")
    else if (t ~ /^"nodes":/) take_array(t, "nodes", "{\"id\":")
    else if (t ~ /^"placements":/) take_array(t, "placements", "{\"container\":")
    else if (t ~ /^"relationships":/) take_array(t, "relationships", "{\"from\":")
    else if (t ~ /^"parameters":/) take_array(t, "parameters", "{\"parameter\":")
    else if (t ~ /^"diffs":/) take_array(t, "diffs", "{\"change\":")
    else if (t ~ /^"unmapped":/) take_array(t, "unmapped", "{\"tool\":")
    else if (t ~ /^"catalog":/) take_array(t, "catalog", "{\"catalog\":")
    else if (t ~ /^"[a-z_]+": \[$/) die("unknown array " t)
  }
  if (status != "drawn" && status != "refused") die("status is missing")
}
function list_environments(   i, e, env_seen) {
  ne = 0
  for (i = 1; i <= count["environments"] + 0; i++) {
    e = jget(held["environments", i], "environment")
    if (!(e in env_seen)) { env_seen[e] = 1; env_name[++ne] = e }
  }
}
