function reason_prose(r) {
  if (r == "live-connection-requested")
    return "A live connection was requested. No live adapter is shipped, and offline declarations were not read. No diagram was drawn."
  if (r == "partial-read")
    return "More than one schema mechanism is declared, and at least one has no shipped adapter. Drawing the shipped subset would be a partial read. No diagram was drawn."
  if (r == "no-declared-schema")
    return "No shipped schema declaration was found in tracked files. No diagram was drawn."
  if (r == "not-a-git-repository")
    return "The subject is not a git repository, so tracked declarations cannot be separated from untracked files. No diagram was drawn."
  if (r == "implicit-many-to-many")
    return "A Prisma schema declares a many-to-many with no foreign-key fields. Cardinality was not guessed. No diagram was drawn."
  if (r == "ef-fluent-unreadable")
    return "An Entity Framework fluent chain is outside the readable subset (HasOne or HasMany with a generic or lambda navigation, from Entity<T>() or the one IEntityTypeConfiguration<T> class in a file; one foreign-key column, HasForeignKey(\"Column\") or HasForeignKey(e => e.Column); IsRequired(), IsRequired(true) or IsRequired(false), or a foreign-key property declared as T?, Nullable<T> or a built-in value type). No diagram was drawn."
  if (r == "sql-alter-unreadable")
    return "A SQL migration uses an ALTER TABLE action or foreign-key clause outside the readable subset (ADD COLUMN, DROP COLUMN, ADD FOREIGN KEY, UNIQUE or PRIMARY KEY, and DROP CONSTRAINT of one the migrations declared). Replaying it would leave the schema wrong. No diagram was drawn."
  if (r == "unsupported")
    return "A Prisma schema contains a block comment or another construct this adapter does not read. No diagram was drawn."
  if (r == "unknown-cardinality")
    return "A composite foreign key has no unique or primary-key column set inside it, so whether the relationship is one-to-one or one-to-many is not readable. Cardinality was not guessed. No diagram was drawn."
  if (r == "unresolved-target" || r == "unreadable-relation")
    return "A Prisma relation does not name a model and foreign-key fields in the same schema file. No diagram was drawn."
  if (r == "optionality-disagrees")
    return "A Prisma relation field and its scalar foreign key disagree on optionality. The conflict was not resolved. No diagram was drawn."
  if (r == "scope-unresolved")
    return "More than one module declares a schema. Pass --scope <module> or --scope all. No diagram was drawn."
  if (r == "unknown-module")
    return "The requested module is not in the record. No diagram was drawn."
  return "The record refused to draw a diagram."
}
function choose_scope(   i, found) {
  exit_code = 0
  selected = ""
  if (status == "refused") {
    draw = 0
    scope_out = "none"
  } else if (scope_arg == "all") {
    draw = 1
    scope_out = "all"
    for (i = 1; i <= nm; i++) in_scope[mid[i]] = 1
  } else if (scope_arg == "module" || scope_arg == "") {
    if (nm == 1) {
      draw = 1
      scope_out = mid[1]
      in_scope[mid[1]] = 1
    } else if (nm == 0) {
      draw = 1
      scope_out = "none"
    } else {
      draw = 0
      status = "refused"
      reason = "scope-unresolved"
      scope_out = "unresolved"
      exit_code = 3
    }
  } else {
    found = 0
    for (i = 1; i <= nm; i++) if (mid[i] == scope_arg) found = 1
    if (!found) {
      draw = 0
      status = "refused"
      reason = "unknown-module"
      scope_out = scope_arg
      exit_code = 3
    } else {
      draw = 1
      scope_out = scope_arg
      in_scope[scope_arg] = 1
    }
  }
}
function qualify_names(   i, m, nscope) {
  nscope = 0
  for (m in in_scope) nscope++
  if (nscope > 1) for (i = 1; i <= ne; i++) { ename[i] = eid[i]; name_of[eid[i]] = eid[i] }
}
function write_heading() {
  print "# Data model" > md
  print "" > md
  print "Generated on " generated "." > md
  print "" > md
  print "Subject: " safe(subject) "." > md
  print "" > md
  print "Status: " status "." > md
  print "" > md
  if (status == "refused") {
    print "Reason: " reason "." > md
    print "" > md
    print reason_prose(reason) > md
    print "" > md
  } else {
    print "Source tier: " tier " (" tool ")." > md
    print "" > md
    print "Dialect: " dialect ". The key is diagram_dialect.data (mermaid or dbml, default mermaid)." > md
    print "" > md
    print "Scope: " scope_out "." > md
    print "" > md
    if (columns) print "Columns: included." > md
    else print "Columns: omitted. Pass --include-columns to show them." > md
    print "" > md
  }
}
function write_mechanisms(   i, item) {
  print "## Mechanisms" > md
  print "" > md
  if (nmech == 0) {
    print "No schema mechanism was recognized." > md
    print "" > md
  } else {
    print "| Name | Tier | Shipped | Evidence |" > md
    print "|---|---|---|---|" > md
    for (i = 1; i <= nmech; i++) {
      item = held["mechanisms", idx["mechanisms", i]]
      print "| " safe(jget(item, "name")) " | " safe(jget(item, "tier")) " | " safe(jget(item, "shipped")) " | " safe(jget(item, "evidence")) " |" > md
    }
    print "" > md
  }
}
function write_modules(   i) {
  print "## Modules" > md
  print "" > md
  if (nm == 0) print "None." > md
  for (i = 1; i <= nm; i++) print "- " safe(mid[i]) > md
  print "" > md
}
function write_mismatches(   i, item) {
  print "## Mismatches" > md
  print "" > md
  if (nmis == 0) {
    print "None." > md
    print "" > md
  } else {
    print "| Kind | Detail | Evidence |" > md
    print "|---|---|---|" > md
    for (i = 1; i <= nmis; i++) {
      item = held["mismatches", idx["mismatches", i]]
      print "| " safe(jget(item, "kind")) " | " safe(jget(item, "detail")) " | " safe(jget(item, "evidence")) " |" > md
    }
    print "" > md
  }
}
function select_drawn(   i, fin, tin) {
  for (i = 1; i <= ne; i++) if (nm == 0 || (emod[i] in in_scope) || scope_out == "all") {
    drawn_e++
    keep_e[eid[i]] = 1
    show_e[drawn_e] = i
  }
  next_r = 0
  for (i = 1; i <= nr; i++) {
    fin = (rfrom[i] in keep_e)
    tin = (rel_to[i] in keep_e)
    if (fin && tin) {
      drawn_r++
      show_r[drawn_r] = i
    } else if (fin || tin) {
      next_r++
      outside[next_r] = i
    }
  }
}
function write_outside_scope(   i, ri) {
  print "## Outside the scope" > md
  print "" > md
  print "These relationships name an entity outside the selected module and were not drawn." > md
  print "" > md
  for (i = 1; i <= next_r; i++) {
    ri = outside[i]
    print "- " safe(rfrom[ri]) " -> " safe(rel_to[ri]) " (" safe(rcols[ri]) ")" > md
  }
  print "" > md
}
function write_relationships(   i, ri) {
  print "## Relationships" > md
  print "" > md
  if (drawn_r == 0) {
    print "None in scope." > md
    print "" > md
  } else {
    print "| From | To | Cardinality | Columns | Optional | Evidence |" > md
    print "|---|---|---|---|---|---|" > md
    for (i = 1; i <= drawn_r; i++) {
      ri = show_r[i]
      print "| " safe(name_of[rfrom[ri]]) " | " safe(name_of[rel_to[ri]]) " | " rcard[ri] " | " safe(rcols[ri]) " | " ropt[ri] " | " safe(rev[ri]) " |" > md
    }
    print "" > md
  }
}
function write_columns(   a) {
  print "## Columns" > md
  print "" > md
  print "| Entity | Column | Type | Nullable | PK | FK | Evidence |" > md
  print "|---|---|---|---|---|---|---|" > md
  for (a = 1; a <= na; a++) if (aent[a] in keep_e) {
    print "| " safe(name_of[aent[a]]) " | " safe(aname[a]) " | " safe(atype[a]) " | " isnull[a] " | " apk[a] " | " afk[a] " | " safe(aev[a]) " |" > md
  }
  print "" > md
}
BEGIN {
  read_record()
  index_modules()
  index_entities()
  index_attributes()
  index_relationships()
  nmis = count["mismatches"] + 0
  nmech = count["mechanisms"] + 0
  choose_scope()
  qualify_names()
  write_heading()
  write_mechanisms()
  if (reason == "scope-unresolved" || reason == "unknown-module") {
    write_modules()
  }
  write_mismatches()
  drawn_e = 0
  drawn_r = 0
  if (draw) {
    print "## Diagram" > md
    print "" > md
    select_drawn()
    if (drawn_e == 0) {
      print "No entities were declared in the selected scope. No diagram was drawn." > md
      print "" > md
    } else if (dialect == "mermaid") {
      write_mermaid()
    } else {
      write_dbml()
    }
    if (next_r > 0) {
      write_outside_scope()
    }
    write_relationships()
    if (columns) {
      write_columns()
    }
  }
  printf "data: status=%s reason=%s tier=%s tool=%s modules=%d entities=%d relationships=%d mismatches=%d columns=%s dialect=%s scope=%s\n", \
    status, (reason == "" ? "none" : reason), (tier == "" ? "none" : tier), (tool == "" ? "none" : tool), nm, drawn_e + 0, drawn_r + 0, nmis, (columns ? "yes" : "no"), dialect, scope_out
  exit exit_code
}
