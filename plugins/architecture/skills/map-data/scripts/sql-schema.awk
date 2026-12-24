function entity_id(mod, name) {
  if (mod == ".") return name
  return mod "/" name
}
function module_of(rel,    first) {
  first = rel
  sub(/\/.*/, "", first)
  if (first == rel) return "."
  return first
}
function add_uniq(tab, cols, name) {
  if (cols == "" || cols ~ /[()]/) return
  nuq[tab]++
  uq[tab, nuq[tab]] = cols
  uqname[tab, nuq[tab]] = name
}
function forget(name,    eid, i) {
  eid = entity_id(module, name)
  for (i = 1; i <= nent; i++) if (ent_id[i] == eid) ent_dead[i] = 1
  for (i = 1; i <= nattr; i++) if (attr_entity[i] == eid) attr_dead[i] = 1
  for (i = 1; i <= nrel; i++) if (rel_from[i] == eid || rel_to[i] == eid) rel_dead[i] = 1
}
function add_rel(tab, cols, rest, cname,    nm, refcols, n, c, parts, any_opt) {
  rest = trim(rest)
  nm = rest
  sub(/[ \t]*\(.*/, "", nm)
  sub(/[ \t,;].*/, "", nm)
  refcols = ""
  if (rest ~ /^[^ \t(,;]+[ \t]*\(/) {
    refcols = rest
    sub(/^[^(]*\(/, "", refcols)
    sub(/\).*/, "", refcols)
    refcols = joined_cols(refcols)
  }
  n = split(cols, parts, ",")
  any_opt = 0
  for (c = 1; c <= n; c++) if ((tab SUBSEP parts[c]) in nulls && nulls[tab SUBSEP parts[c]] == 1) any_opt = 1
  nrel++
  rel_from[nrel] = entity_id(module, tab)
  rel_to[nrel] = entity_id(module, stripq(nm))
  rel_dead[nrel] = 0
  rel_tab[nrel] = tab
  rel_cols[nrel] = cols
  rel_refs[nrel] = refcols
  rel_opt[nrel] = any_opt
  rel_ev[nrel] = path ":" sline
  rel_name[nrel] = cname
}
function add_fk(tab, text, cname,    tmp, cols, rest) {
  tmp = text
  sub(/.*[Ff][Oo][Rr][Ee][Ii][Gg][Nn][ \t]+[Kk][Ee][Yy][ \t]*/, "", tmp)
  sub(/^[ \t]*\(/, "", tmp)
  cols = tmp
  sub(/\).*/, "", cols)
  rest = tmp
  sub(/^[^)]*\)/, "", rest)
  if (!match(rest, /[Rr][Ee][Ff][Ee][Rr][Ee][Nn][Cc][Ee][Ss][ \t]+/)) { bad = 1; return }
  add_rel(tab, joined_cols(cols), substr(rest, RSTART + RLENGTH), cname)
}
function column_def(tab, def,    stripped, tok, ntok, cname, ctype, spec, k, nullable, pk, up) {
  stripped = trim(def)
  sub(/,$/, "", stripped)
  if (stripped == "" || stripped ~ /^\(/) return
  ntok = split(stripped, tok, /[ \t]+/)
  if (ntok < 2) return
  cname = stripq(tok[1])
  if (toupper(cname) == "CONSTRAINT") return
  ctype = tok[2]
  sub(/,$/, "", ctype)
  spec = ""
  for (k = 3; k <= ntok; k++) spec = spec (k > 3 ? " " : "") tok[k]
  up = toupper(spec)
  nullable = (up ~ /NOT[ \t]+NULL/ ? "no" : "yes")
  pk = "no"
  if (up ~ /PRIMARY[ \t]+KEY/) { pk = "yes"; nullable = "no"; add_uniq(tab, cname, "") }
  if (up ~ /(^|[^A-Z0-9_])UNIQUE([^A-Z0-9_]|$)/) add_uniq(tab, cname, "")
  nulls[tab SUBSEP cname] = (nullable == "yes" ? 1 : 0)
  nattr++
  attr_entity[nattr] = entity_id(module, tab)
  attr_name[nattr] = cname
  attr_dead[nattr] = 0
  attr_line[nattr] = sprintf("{\"entity\":\"%s\",\"name\":\"%s\",\"type\":\"%s\",\"nullable\":\"%s\",\"pk\":\"%s\",\"fk\":\"no\",\"evidence\":\"%s\"}", jesc(entity_id(module, tab)), jesc(cname), jesc(ctype), nullable, pk, jesc(path ":" sline))
  if (match(spec, /(^|[ \t])[Rr][Ee][Ff][Ee][Rr][Ee][Nn][Cc][Ee][Ss][ \t]+/)) add_rel(tab, cname, substr(spec, RSTART + RLENGTH), "")
}
function table_item(tab, item,    iu, tmp) {
  iu = toupper(item)
  if (iu ~ /FOREIGN[ \t]+KEY/) { add_fk(tab, item, con_name(trim(item))); return }
  if (iu ~ /^[ \t]*(CONSTRAINT[ \t]+[^ \t]+[ \t]+)?(UNIQUE|PRIMARY[ \t]+KEY)[ \t]*\(/ || iu ~ /^[ \t]*UNIQUE[ \t]+(INDEX|KEY)[ \t]/) {
    tmp = item
    sub(/^[^(]*\(/, "", tmp)
    sub(/\).*/, "", tmp)
    add_uniq(tab, joined_cols(tmp), con_name(trim(item)))
    return
  }
  if (iu ~ /^[ \t]*(CONSTRAINT|PRIMARY|CHECK|INDEX|KEY|FULLTEXT|SPATIAL)[ \t]/) return
  column_def(tab, item)
}
function drop_column(tab, col,    eid, i, m) {
  eid = entity_id(module, tab)
  for (i = 1; i <= nattr; i++) if (attr_entity[i] == eid && attr_name[i] == col) attr_dead[i] = 1
  for (i = 1; i <= nrel; i++) {
    if (rel_tab[i] == tab && has_col(rel_cols[i], col)) rel_dead[i] = 1
    if (rel_to[i] == eid && has_col(rel_refs[i], col)) rel_dead[i] = 1
  }
  for (m = 1; m <= nuq[tab]; m++) if (has_col(uq[tab, m], col)) uq[tab, m] = ""
  delete nulls[tab SUBSEP col]
}
function drop_constraint(tab, name,    i, m, hit) {
  hit = 0
  if (name == "") { bad = 1; return }
  for (i = 1; i <= nrel; i++) if (!rel_dead[i] && rel_tab[i] == tab && rel_name[i] == name) { rel_dead[i] = 1; hit = 1 }
  for (m = 1; m <= nuq[tab]; m++) if (uq[tab, m] != "" && uqname[tab, m] == name) { uq[tab, m] = ""; hit = 1 }
  if (!hit) bad = 1
}
function drop_index(name,    t, m) {
  if (name == "") return
  for (t in nuq) for (m = 1; m <= nuq[t]; m++) if (uq[t, m] != "" && uqname[t, m] == name) uq[t, m] = ""
}
function alter_stmt(s,    tmp, tab, rest, n, i, a, au, name) {
  tmp = s
  sub(/^[ \t]*[Aa][Ll][Tt][Ee][Rr][ \t]+[Tt][Aa][Bb][Ll][Ee][ \t]+/, "", tmp)
  sub(/^[Ii][Ff][ \t]+[Ee][Xx][Ii][Ss][Tt][Ss][ \t]+/, "", tmp)
  sub(/^[Oo][Nn][Ll][Yy][ \t]+/, "", tmp)
  tab = tmp
  sub(/[ \t].*/, "", tab)
  rest = substr(tmp, length(tab) + 1)
  sub(/[ \t]*;.*/, "", rest)
  tab = stripq(tab)
  n = split_actions(rest)
  for (i = 1; i <= n; i++) {
    a = trim(acts[i])
    au = toupper(a)
    if (au ~ /^ADD[ \t]+(CONSTRAINT[ \t]+[^ \t]+[ \t]+)?(UNIQUE|PRIMARY[ \t]+KEY)[ \t]*\(/) {
      tmp = a
      sub(/^[^(]*\(/, "", tmp)
      sub(/\).*/, "", tmp)
      add_uniq(tab, joined_cols(tmp), con_name(a))
    } else if (au ~ /^ADD[ \t]+(CONSTRAINT[ \t]+[^ \t]+[ \t]+)?FOREIGN[ \t]+KEY[ \t]*\(/) {
      add_fk(tab, a, con_name(a))
    } else if (au ~ /^ADD[ \t]+COLUMN[ \t]/) {
      tmp = a
      sub(/^[Aa][Dd][Dd][ \t]+[Cc][Oo][Ll][Uu][Mm][Nn][ \t]+/, "", tmp)
      sub(/^[Ii][Ff][ \t]+[Nn][Oo][Tt][ \t]+[Ee][Xx][Ii][Ss][Tt][Ss][ \t]+/, "", tmp)
      column_def(tab, tmp)
    } else if (au ~ /^DROP[ \t]+COLUMN[ \t]/) {
      tmp = a
      sub(/^[Dd][Rr][Oo][Pp][ \t]+[Cc][Oo][Ll][Uu][Mm][Nn][ \t]+/, "", tmp)
      sub(/^[Ii][Ff][ \t]+[Ee][Xx][Ii][Ss][Tt][Ss][ \t]+/, "", tmp)
      sub(/[ \t].*/, "", tmp)
      drop_column(tab, stripq(tmp))
    } else if (au ~ /^DROP[ \t]+CONSTRAINT[ \t]/) {
      tmp = a
      sub(/^[Dd][Rr][Oo][Pp][ \t]+[Cc][Oo][Nn][Ss][Tt][Rr][Aa][Ii][Nn][Tt][ \t]+/, "", tmp)
      sub(/^[Ii][Ff][ \t]+[Ee][Xx][Ii][Ss][Tt][Ss][ \t]+/, "", tmp)
      sub(/[ \t].*/, "", tmp)
      drop_constraint(tab, stripq(tmp))
    } else bad = 1
  }
}
