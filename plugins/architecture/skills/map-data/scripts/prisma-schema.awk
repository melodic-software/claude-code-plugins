function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
function base_type(t) {
  sub(/\?$/, "", t)
  sub(/\[\]$/, "", t)
  return t
}
function is_list(t) { return t ~ /\[\]$/ }
function is_opt(t) { return t ~ /\?$/ || t ~ /\?\[\]$/ }
function jesc(s) {
  gsub(/\\/, "\\\\", s)
  gsub(/"/, "\\\"", s)
  gsub(/\t/, "\\t", s)
  return s
}
function entity_id(mod, name) {
  if (mod == ".") return name
  return mod "/" name
}
function bracket_list(s, key,    i, rest, end) {
  i = index(s, key)
  if (i == 0) return ""
  rest = substr(s, i + length(key))
  i = index(rest, "[")
  if (i == 0) return ""
  rest = substr(rest, i + 1)
  end = index(rest, "]")
  if (end == 0) return ""
  rest = substr(rest, 1, end - 1)
  gsub(/[[:space:]]/, "", rest)
  return rest
}
BEGIN { nlines = 0; nmodels = 0 }
{
  line = $0
  sub(/\r$/, "", line)
  if (line ~ /\/\*/) { unsupported = 1 }
  nlines++
  lines[nlines] = line
  if (line ~ /^[ \t]*model[ \t]+[A-Za-z_]/) {
    tmp = line
    sub(/^[ \t]*model[ \t]+/, "", tmp)
    sub(/[^A-Za-z0-9_].*/, "", tmp)
    nmodels++
    models[nmodels] = tmp
    model_at[tmp] = 1
  }
}
END {
  if (unsupported) {
    printf "unsupported\n" > out_flag
    exit 0
  }
  inmodel = 0
  model = ""
  nf = 0
  for (li = 1; li <= nlines; li++) {
    line = lines[li]
    if (line ~ /^[ \t]*\/\//) continue
    if (line ~ /\/\//) {
      copy = line
      out = ""
      instr = 0
      for (ci = 1; ci <= length(copy); ci++) {
        c = substr(copy, ci, 1)
        if (c == "\"" && (ci == 1 || substr(copy, ci - 1, 1) != "\\")) instr = !instr
        if (!instr && c == "/" && substr(copy, ci + 1, 1) == "/") break
        out = out c
      }
      line = out
    }
    if (line ~ /^[ \t]*model[ \t]+[A-Za-z_]/) {
      tmp = line
      sub(/^[ \t]*model[ \t]+/, "", tmp)
      sub(/[^A-Za-z0-9_].*/, "", tmp)
      inmodel = 1
      model = tmp
      eid = entity_id(module, model)
      printf "{\"id\":\"%s\",\"name\":\"%s\",\"module\":\"%s\",\"evidence\":\"%s\"}\n", jesc(eid), jesc(model), jesc(module), jesc(path ":" li) >> out_ents
      continue
    }
    if (inmodel && line ~ /^[ \t]*\}/) { inmodel = 0; model = ""; continue }
    if (!inmodel) continue
    if (line ~ /^[ \t]*@@(unique|id)/) {
      set = bracket_list(line, (line ~ /^[ \t]*@@unique/ ? "@@unique" : "@@id"))
      gsub(/\([^)]*\)/, "", set)
      if (set != "") { nset[model]++; mset[model, nset[model]] = set }
    }
    if (line ~ /^[ \t]*@@/) continue
    stripped = trim(line)
    if (stripped == "" || substr(stripped, 1, 1) == "@") continue
    ntok = split(stripped, tok, /[ \t]+/)
    if (ntok < 2) continue
    fname = tok[1]
    ftype = tok[2]
    attrs = ""
    for (ti = 3; ti <= ntok; ti++) attrs = attrs tok[ti] " "
    nf++
    field_model[nf] = model
    field_name[nf] = fname
    field_type[nf] = ftype
    field_attrs[nf] = attrs
    field_line[nf] = li
    field_pk[nf] = (index(attrs, "@id") > 0)
    field_unique[nf] = (attrs ~ /(^|[^A-Za-z0-9_])@unique([^A-Za-z0-9_]|$)/)
    field_opt[nf] = (is_opt(ftype) ? 1 : 0)
    field_list[nf] = (is_list(ftype) ? 1 : 0)
    field_base[nf] = base_type(ftype)
    field_has_fields[nf] = (index(attrs, "fields:") > 0)
  }
  for (i = 1; i <= nf; i++) {
    if (!field_list[i]) continue
    if (!(field_base[i] in model_at)) continue
    for (j = 1; j <= nf; j++) {
      if (field_model[j] != field_base[i]) continue
      if (!field_list[j]) continue
      if (field_base[j] != field_model[i]) continue
      if (field_has_fields[i] || field_has_fields[j]) continue
      has_fk = 0
      for (k = 1; k <= nf; k++) {
        if (!field_has_fields[k]) continue
        if ((field_model[k] == field_model[i] && field_base[k] == field_model[j]) || (field_model[k] == field_model[j] && field_base[k] == field_model[i]))
          has_fk = 1
      }
      if (!has_fk) implicit = 1
    }
  }
  if (implicit) {
    printf "implicit-many-to-many\n" > out_flag
    exit 0
  }
  for (i = 1; i <= nf; i++) {
    model = field_model[i]
    base = field_base[i]
    is_rel = (base in model_at)
    if (is_rel) continue
    nullable = (field_opt[i] ? "yes" : "no")
    pk = (field_pk[i] ? "yes" : "no")
    eid = entity_id(module, model)
    printf "{\"entity\":\"%s\",\"name\":\"%s\",\"type\":\"%s\",\"nullable\":\"%s\",\"pk\":\"%s\",\"fk\":\"no\",\"evidence\":\"%s\"}\n", \
      jesc(eid), jesc(field_name[i]), jesc(base), nullable, pk, jesc(path ":" field_line[i]) >> out_attrs
    scalar_opt[model SUBSEP field_name[i]] = field_opt[i]
    scalar_unique[model SUBSEP field_name[i]] = field_unique[i]
    scalar_pk[model SUBSEP field_name[i]] = field_pk[i]
  }
  for (i = 1; i <= nf; i++) {
    if (!field_has_fields[i]) continue
    if (!(field_base[i] in model_at)) {
      printf "unresolved-target\n" > out_flag
      exit 0
    }
    cols = bracket_list(field_attrs[i], "fields:")
    if (cols == "") {
      printf "unreadable-relation\n" > out_flag
      exit 0
    }
    refs = bracket_list(field_attrs[i], "references:")
    nsplit = split(cols, col, ",")
    disagree = 0
    for (c = 1; c <= nsplit; c++) {
      key = field_model[i] SUBSEP col[c]
      fkset[col[c]] = 1
      if (key in scalar_opt && scalar_opt[key] != field_opt[i]) disagree = 1
    }
    if (disagree) {
      printf "optionality-disagrees\n" > out_flag
      exit 0
    }
    uniq = 0
    for (c = 1; c <= nsplit; c++) {
      key = field_model[i] SUBSEP col[c]
      if (scalar_unique[key] == 1 || scalar_pk[key] == 1) uniq = 1
    }
    for (m = 1; m <= nset[field_model[i]] && !uniq; m++) {
      nmc = split(mset[field_model[i], m], mc, ",")
      inside = 1
      for (c = 1; c <= nmc; c++) if (!(mc[c] in fkset)) inside = 0
      if (inside) uniq = 1
    }
    for (c = 1; c <= nsplit; c++) delete fkset[col[c]]
    if (!uniq && nsplit > 1) {
      printf "unknown-cardinality\n" > out_flag
      exit 0
    }
    kind = (uniq ? "one-to-one" : "one-to-many")
    if (uniq) token = (field_opt[i] ? "|o--o|" : "||--o|")
    else token = (field_opt[i] ? "|o--o{" : "||--o{")
    opt = (field_opt[i] ? "yes" : "no")
    from = entity_id(module, field_model[i])
    to = entity_id(module, field_base[i])
    printf "{\"from\":\"%s\",\"to\":\"%s\",\"cardinality\":\"%s\",\"columns\":\"%s\",\"references\":\"%s\",\"optional\":\"%s\",\"kind\":\"%s\",\"evidence\":\"%s\",\"tool\":\"prisma\"}\n", \
      jesc(from), jesc(to), token, jesc(cols), jesc(refs), opt, kind, jesc(path ":" field_line[i]) >> out_rels
  }
}
