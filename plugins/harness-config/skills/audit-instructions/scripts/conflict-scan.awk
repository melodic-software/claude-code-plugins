function cut_lead(t,   off, tail, cs, hl) {
  off = 0; tail = t
  while (match(tail, bnd)) {
    off += RSTART + RLENGTH - 1
    tail = substr(tail, RSTART + RLENGTH)
  }
  if (off > 0) t = substr(t, off + 1)
  off = 0; tail = t
  while (match(tail, coord)) {
    cs = RSTART
    match(substr(tail, cs), coordhead)
    hl = RLENGTH
    off += cs + hl - 1
    tail = substr(tail, cs + hl)
  }
  if (off > 0) t = substr(t, off + 1)
  return t
}
function path_kind(file,   n, parts, i, kind, prefix) {
  n = split(file, parts, "/")
  kind = "always"; prefix = ""
  for (i = 1; i < n; i++) {
    if (parts[i] == "skills" && i + 1 < n) kind = "skill:" prefix "skills/" parts[i + 1]
    else if (parts[i] == "rules") kind = "rule"
    prefix = prefix parts[i] "/"
  }
  return kind
}
function add_globs(v,   i, c, depth, g) {
  gsub(/\r/, "", v)
  sub(/^[ ]*\[/, "", v)
  sub(/\][ ]*$/, "", v)
  v = v ","
  depth = 0; g = ""
  for (i = 1; i <= length(v); i++) {
    c = substr(v, i, 1)
    if (c == "{") depth++
    else if (c == "}") depth--
    if (c != "," || depth > 0) { g = g c; continue }
    gsub(/^[ "\047]+|[ "\047]+$/, "", g)
    sub(/^\.\//, "", g)
    gsub(/ /, "\001", g)
    if (g != "") globs = globs " path:" g
    g = ""
  }
}
function glob_lit(g,   i) {
  i = match(g, /[*?[{]/)
  return i ? substr(g, 1, i - 1) : g
}
function globs_overlap(a, b,   la, lb) {
  la = glob_lit(a); lb = glob_lit(b)
  if (la == "" || lb == "") return 1
  return substr(la, 1, length(lb)) == lb || substr(lb, 1, length(la)) == la
}
function overlap(a, b,   na, nb, ta, tb, i, j) {
  if (a == "always" || b == "always") return 1
  if (a ~ /^skill:/ || b ~ /^skill:/) return 1
  na = split(a, ta, " "); nb = split(b, tb, " ")
  for (i = 1; i <= na; i++)
    for (j = 1; j <= nb; j++)
      if (globs_overlap(substr(ta[i], 6), substr(tb[j], 6))) return 1
  return 0
}
function classify(file, lineno, ent, prewindow, postwindow, window,   pol, exc, key) {
  if (window ~ gated && window ~ conditional) return
  if (prewindow ~ prohibit || postwindow ~ prohibit) pol = "prohibit"
  else if (window ~ mandate) pol = "mandate"
  else return
  exc = (window ~ exception) ? "yes" : "no"
  key = pol SUBSEP ent SUBSEP file SUBSEP lineno SUBSEP exc
  if (key in seen) return
  seen[key] = 1
  n = ++count[pol, ent]
  rec[pol, ent, n] = file SUBSEP lineno SUBSEP exc
  entities[ent] = 1
}
{
  file = $0
  while ((getline line < file) > 0) {
    lineno++
    gsub(/\t/, " ", line)
    if (lineno == 1) {
      infm = (line ~ /^---[ \r]*$/); inpaths = 0; globs = ""
    } else if (infm) {
      if (line ~ /^---[ \r]*$/) infm = 0
      else if (line ~ /^paths:/) { inpaths = 1; v = line; sub(/^paths:/, "", v); add_globs(v) }
      else if (inpaths && line ~ /^ *- /) { v = line; sub(/^ *- /, "", v); add_globs(v) }
      else inpaths = 0
    }
    pad = " " tolower(line) " "
    rest = line
    base = 0
    while (match(rest, entpat)) {
      mstart = RSTART
      mlen = RLENGTH
      s = base + mstart
      e = s + mlen - 1
      ent = substr(rest, mstart, mlen)
      gsub(/`/, "", ent)
      ws = s - w
      if (ws < 1) ws = 1
      post = substr(pad, e + 2, w)
      if (match(post, bnd)) post = substr(post, 1, RSTART - 1)
      if (match(post, coord)) post = substr(post, 1, RSTART - 1)
      pre = cut_lead(substr(pad, ws + 1, s - ws))
      classify(file, lineno, ent, \
        " " pre " ", \
        " " post " ", \
        " " pre " " tolower(ent) " " post " ")
      base = e
      rest = substr(rest, mstart + mlen)
    }
  }
  close(file)
  kind = path_kind(file)
  if (kind == "rule") kind = (globs != "") ? substr(globs, 2) : "always"
  scope[file] = kind
  lineno = 0; globs = ""
}
END {
  for (ent in entities) {
    for (i = 1; i <= count["mandate", ent]; i++) {
      split(rec["mandate", ent, i], a, SUBSEP)
      for (j = 1; j <= count["prohibit", ent]; j++) {
        split(rec["prohibit", ent, j], b, SUBSEP)
        if (a[1] == b[1]) continue
        if (!overlap(scope[a[1]], scope[b[1]])) continue
        flags = ""
        if (scope[a[1]] != "always" || scope[b[1]] != "always") flags = "conditional"
        if (a[3] == "yes") flags = (flags == "") ? "exception-A" : flags "+exception-A"
        if (b[3] == "yes") flags = (flags == "") ? "exception-B" : flags "+exception-B"
        if (flags == "") flags = "-"
        print a[1] ":" a[2] "|" b[1] ":" b[2] "|" ent "|" flags
      }
    }
  }
}
