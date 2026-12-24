function mm(s) {
  s = safe(s)
  if (s ~ /^[A-Za-z0-9_]+$/) return s
  return "\"" s "\""
}
function mtype(t,    x) {
  x = tolower(t)
  if (x ~ /^(int|integer|bigint|smallint|serial)$/) return "int"
  if (x ~ /^(string|text|varchar|char|nvarchar|citext)$/) return "string"
  if (x ~ /^(bool|boolean)$/) return "boolean"
  if (x ~ /^(datetime|timestamp|date|time)$/) return "datetime"
  if (x ~ /^(float|double|decimal|numeric|real)$/) return "float"
  if (x ~ /^[a-z][a-z0-9_]*$/) return x
  return "string"
}
function dbml_cols(s,    n, k, parts, out) {
  n = split(s, parts, ",")
  if (n == 1) return "\"" safe(parts[1]) "\""
  out = ""
  for (k = 1; k <= n; k++) out = out (k > 1 ? ", " : "") "\"" safe(parts[k]) "\""
  return "(" out ")"
}
function write_mermaid(   i, a, ei, ri, id, any, mark) {
  print "```mermaid" > md
  print "erDiagram" > md
  for (i = 1; i <= drawn_e; i++) {
    ei = show_e[i]
    id = eid[ei]
    if (columns) {
      any = 0
      for (a = 1; a <= na; a++) if (aent[a] == id) any = 1
      if (!any) print "  " mm(ename[ei]) > md
      else {
        print "  " mm(ename[ei]) " {" > md
        for (a = 1; a <= na; a++) if (aent[a] == id) {
          mark = ""
          if (apk[a] == "yes" && afk[a] == "yes") mark = " PK, FK"
          else if (apk[a] == "yes") mark = " PK"
          else if (afk[a] == "yes") mark = " FK"
          print "    " mtype(atype[a]) " " safe(aname[a]) mark > md
        }
        print "  }" > md
      }
    } else {
      print "  " mm(ename[ei]) > md
    }
  }
  for (i = 1; i <= drawn_r; i++) {
    ri = show_r[i]
    print "  " mm(name_of[rel_to[ri]]) " " rcard[ri] " " mm(name_of[rfrom[ri]]) " : \"" safe(rcols[ri]) "\"" > md
  }
  print "```" > md
  print "" > md
}
function write_dbml(   i, a, ei, ri, id, flags, op, target) {
  print "The diagram is data-model.dbml." > md
  print "" > md
  print "// Generated on " safe(generated) "." > dbml
  print "// Source tier: " safe(tier) " (" safe(tool) ")." > dbml
  print "// Columns: " (columns ? "included" : "omitted") "." > dbml
  for (i = 1; i <= drawn_e; i++) {
    ei = show_e[i]
    id = eid[ei]
    print "Table \"" safe(ename[ei]) "\" {" > dbml
    if (columns) {
      for (a = 1; a <= na; a++) if (aent[a] == id) {
        flags = ""
        if (apk[a] == "yes") flags = flags "pk"
        if (isnull[a] == "yes") flags = (flags == "" ? "null" : flags ", null")
        if (flags == "") print "  " safe(aname[a]) " " mtype(atype[a]) > dbml
        else print "  " safe(aname[a]) " " mtype(atype[a]) " [" flags "]" > dbml
      }
    }
    print "}" > dbml
  }
  for (i = 1; i <= drawn_r; i++) {
    ri = show_r[i]
    op = (rcard[ri] ~ /\|$/ ? "-" : ">")
    target = "\"" safe(name_of[rel_to[ri]]) "\""
    if (rref[ri] == "") {
      print "// Ref: \"" safe(name_of[rfrom[ri]]) "\"." dbml_cols(rcols[ri]) " " op " " target " (referenced column not declared)" > dbml
      continue
    }
    print "Ref: \"" safe(name_of[rfrom[ri]]) "\"." dbml_cols(rcols[ri]) " " op " " target "." dbml_cols(rref[ri]) > dbml
  }
}
