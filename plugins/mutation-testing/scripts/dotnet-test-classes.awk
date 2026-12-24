function punct(c) {
  if (c == ";") {
    if (pend != "") { filens = pend; pend = "" }
  } else if (c == "{") {
    depth++
    if (pend != "") { nsn++; nsname[nsn] = pend; nsdepth[nsn] = depth; pend = "" }
  } else if (c == "}") {
    if (nsn && depth == nsdepth[nsn]) nsn--
    depth--
  }
}
function emit(name, generic,   k, full) {
  full = filens
  for (k = 1; k <= nsn; k++) full = (full == "" ? "" : full ".") nsname[k]
  full = (full == "" ? "" : full ".") name
  cur = full
  if (!(full in gen)) { order[++count] = full; gen[full] = generic }
}
{
  sub(/\r$/, "")
  line = $0
  if (mode == "" && line ~ /^[ \t]*#/) next
  clean = ""
  n = length(line)
  i = 1
  while (i <= n) {
    c = substr(line, i, 1)
    if (mode == "block") { if (substr(line, i, 2) == "*/") { mode = ""; i += 2 } else i++; continue }
    if (mode == "raw") { if (substr(line, i, length(rawq)) == rawq) { mode = ""; i += length(rawq) } else i++; continue }
    if (mode == "vstr") {
      if (c != "\"") i++
      else if (substr(line, i + 1, 1) == "\"") i += 2
      else { mode = ""; i++ }
      continue
    }
    if (mode == "str" || mode == "chr") {
      if (c == "\\") i += 2
      else { if (c == (mode == "str" ? "\"" : "\047")) mode = ""; i++ }
      continue
    }
    if (substr(line, i, 2) == "//") break
    if (substr(line, i, 2) == "/*") { mode = "block"; i += 2; clean = clean " "; continue }
    if (c == "\"") {
      p1 = i > 1 ? substr(line, i - 1, 1) : ""
      p2 = i > 2 ? substr(line, i - 2, 1) : ""
      q = 1
      while (substr(line, i + q, 1) == "\"") q++
      clean = clean " "
      if (p1 == "@" || (p1 == "$" && p2 == "@")) { mode = "vstr"; i++ }
      else if (q >= 3) { mode = "raw"; rawq = substr(line, i, q); i += q }
      else { mode = "str"; i++ }
      continue
    }
    if (c == "\047") { mode = "chr"; i++; clean = clean " "; continue }
    clean = clean c
    i++
  }
  if (mode == "str" || mode == "chr") mode = ""
  rest = " " clean
  while (match(rest, /[{};]|[^A-Za-z0-9_@.](namespace|class)[ \t]+@?[A-Za-z_][A-Za-z0-9_.]*/)) {
    tok = substr(rest, RSTART, RLENGTH)
    rest = substr(rest, RSTART + RLENGTH)
    if (RLENGTH == 1) { punct(tok); continue }
    c = substr(tok, 1, 1)
    if (c == "{" || c == "}" || c == ";") punct(c)
    split(substr(tok, 2), w, /[ \t]+/)
    name = w[2]
    gsub(/@/, "", name)
    if (w[1] == "namespace") pend = name
    else {
      sub(/[^A-Za-z0-9_].*/, "", name)
      if (name == "where") continue
      if (depth == (nsn ? nsdepth[nsn] : 0)) emit(name, rest ~ /^[ \t]*</ ? 1 : 0)
      else if (cur != "") nested[cur] = 1
    }
  }
}
END {
  for (k = 1; k <= count; k++) print order[k] "\t" gen[order[k]] "\t" (order[k] in nested ? 1 : 0)
}
