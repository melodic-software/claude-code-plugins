function flush_alt() {
  if (!alt) return
  sline = alt_line
  alter_stmt(stmt)
  alt = 0
  stmt = ""
}
BEGIN { path = ""; module = "."; inn = 0; fline = 0; alt = 0; bad = 0 }
{
  raw = $0
  sub(/\r$/, "", raw)
  if (raw ~ /^-- MAPDATA FILE /) {
    flush_alt()
    path = substr(raw, 17)
    module = module_of(path)
    inn = 0
    fline = 0
    next
  }
  fline++
  sline = fline
  line = raw
  if (line ~ /--/) {
    out = ""; instr = 0
    for (ci = 1; ci <= length(line); ci++) {
      c = substr(line, ci, 1)
      if (c == "'") instr = !instr
      if (!instr && c == "-" && substr(line, ci + 1, 1) == "-") break
      out = out c
    }
    line = out
  }
  if (alt) {
    stmt = stmt " " line
    if (line ~ /;/) flush_alt()
    next
  }
  up = toupper(line)
  if (!inn && up ~ /^[ \t]*DROP[ \t]+TABLE[ \t]/) {
    tmp = line
    sub(/.*[Tt][Aa][Bb][Ll][Ee][ \t]+/, "", tmp)
    sub(/[ \t]*;.*/, "", tmp)
    sub(/^[Ii][Ff][ \t]+[Ee][Xx][Ii][Ss][Tt][Ss][ \t]+/, "", tmp)
    tmp = stripq(trim(tmp))
    sub(/[ \t].*/, "", tmp)
    forget(tmp)
    next
  }
  if (!inn && up ~ /^[ \t]*CREATE[ \t]+TABLE[ \t]/) {
    tmp = line
    sub(/.*[Tt][Aa][Bb][Ll][Ee][ \t]+/, "", tmp)
    sub(/^[Ii][Ff][ \t]+[Nn][Oo][Tt][ \t]+[Ee][Xx][Ii][Ss][Tt][Ss][ \t]+/, "", tmp)
    tmp = trim(tmp)
    sub(/[ \t]*\(.*/, "", tmp)
    tname = stripq(tmp)
    sub(/[ \t].*/, "", tname)
    forget(tname)
    nuq[tname] = 0
    inn = 1
    cur = tname
    eid = entity_id(module, cur)
    nent++
    ent_id[nent] = eid
    ent_dead[nent] = 0
    ent_line[nent] = sprintf("{\"id\":\"%s\",\"name\":\"%s\",\"module\":\"%s\",\"evidence\":\"%s\"}", jesc(eid), jesc(cur), jesc(module), jesc(path ":" fline))
    body = line
    if (sub(/^[^(]*\(/, "", body)) {
      closed = close_pos(body)
      if (closed > 0) body = substr(body, 1, closed - 1)
      if (trim(body) != "") {
        nn = split_actions(body)
        for (k = 1; k <= nn; k++) table_item(cur, acts[k])
      }
      if (closed > 0) { inn = 0; cur = "" }
    }
    next
  }
  if (!inn && up ~ /^[ \t]*CREATE[ \t]+UNIQUE[ \t]+INDEX[ \t]/ && up !~ /[ \t]WHERE[ \t]/ && (p = index(up, " ON ")) > 0) {
    iname = line
    sub(/^[ \t]*[Cc][Rr][Ee][Aa][Tt][Ee][ \t]+[Uu][Nn][Ii][Qq][Uu][Ee][ \t]+[Ii][Nn][Dd][Ee][Xx][ \t]+/, "", iname)
    sub(/^[Cc][Oo][Nn][Cc][Uu][Rr][Rr][Ee][Nn][Tt][Ll][Yy][ \t]+/, "", iname)
    sub(/^[Ii][Ff][ \t]+[Nn][Oo][Tt][ \t]+[Ee][Xx][Ii][Ss][Tt][Ss][ \t]+/, "", iname)
    sub(/[ \t(].*/, "", iname)
    tmp = substr(line, p + 4)
    sub(/^[ \t]*[Oo][Nn][Ll][Yy][ \t]+/, "", tmp)
    itab = tmp
    sub(/[ \t]*(\(|[Uu][Ss][Ii][Nn][Gg][ \t]).*/, "", itab)
    sub(/^[^(]*\(/, "", tmp)
    sub(/\).*/, "", tmp)
    add_uniq(stripq(itab), joined_cols(tmp), stripq(iname))
    next
  }
  if (!inn && up ~ /^[ \t]*DROP[ \t]+INDEX[ \t]/) {
    tmp = line
    sub(/^[ \t]*[Dd][Rr][Oo][Pp][ \t]+[Ii][Nn][Dd][Ee][Xx][ \t]+/, "", tmp)
    sub(/^[Cc][Oo][Nn][Cc][Uu][Rr][Rr][Ee][Nn][Tt][Ll][Yy][ \t]+/, "", tmp)
    sub(/^[Ii][Ff][ \t]+[Ee][Xx][Ii][Ss][Tt][Ss][ \t]+/, "", tmp)
    sub(/[ \t]*;.*/, "", tmp)
    sub(/[ \t]+[Oo][Nn][ \t].*/, "", tmp)
    nn = split(tmp, parts, ",")
    for (k = 1; k <= nn; k++) drop_index(stripq(parts[k]))
    next
  }
  if (!inn && up ~ /^[ \t]*ALTER[ \t]+TABLE[ \t]/) {
    alt = 1
    stmt = line
    alt_line = fline
    if (line ~ /;/) flush_alt()
    next
  }
  if (inn && up ~ /^[ \t]*\)/) { inn = 0; cur = ""; next }
  if (!inn) next
  table_item(cur, line)
}
END {
  flush_alt()
  if (bad) print "sql-alter-unreadable" > flag
  for (i = 1; i <= nent; i++) if (!ent_dead[i]) print ent_line[i] >> ents
  for (i = 1; i <= nattr; i++) if (!attr_dead[i]) print attr_line[i] >> attrs
  for (i = 1; i <= nrel; i++) {
    if (rel_dead[i]) continue
    nsplit = split(rel_cols[i], col, ",")
    for (c = 1; c <= nsplit; c++) fkset[col[c]] = 1
    uniq = 0
    for (m = 1; m <= nuq[rel_tab[i]] && !uniq; m++) {
      if (uq[rel_tab[i], m] == "") continue
      nmc = split(uq[rel_tab[i], m], mc, ",")
      inside = 1
      for (c = 1; c <= nmc; c++) if (!(mc[c] in fkset)) inside = 0
      if (inside) uniq = 1
    }
    for (c = 1; c <= nsplit; c++) delete fkset[col[c]]
    if (uniq) { kind = "one-to-one"; token = (rel_opt[i] ? "|o--o|" : "||--o|") }
    else if (nsplit > 1) { kind = "unknown"; token = "unknown" }
    else { kind = "one-to-many"; token = (rel_opt[i] ? "|o--o{" : "||--o{") }
    printf "{\"from\":\"%s\",\"to\":\"%s\",\"cardinality\":\"%s\",\"columns\":\"%s\",\"references\":\"%s\",\"optional\":\"%s\",\"kind\":\"%s\",\"evidence\":\"%s\",\"tool\":\"sql-migration\"}\n", \
      jesc(rel_from[i]), jesc(rel_to[i]), token, jesc(rel_cols[i]), jesc(rel_refs[i]), (rel_opt[i] ? "yes" : "no"), kind, jesc(rel_ev[i]) >> rels
  }
}
