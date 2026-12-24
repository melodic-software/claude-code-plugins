function elem(mode, value, item) {
  if (mode == "deps") pep508(value, item)
  else elem_row(mode, value, item)
}
function finish() {
  if (acc_kind == "dyn") {
    if (index(acc, dq "dependencies" dq) || index(acc, sq "dependencies" sq)) unread("dynamic = " acc)
  } else if (acc_kind == "tbl") unread(acc)
  else elems(acc, acc_kind)
  acc = ""
}
function start_array(kind, k, v, s) {
  if (v !~ /^\[/) { if (kind != "dyn") unread(s); return }
  acc_kind = kind
  acc_key = k
  acc = v
  if (depth(acc) <= 0) finish()
}
function named_table(k, v, s, mode,    p) {
  if (mode == "poetry" && k == "python") return
  if (depth(v) > 0) { acc_kind = "tbl"; acc_key = k; acc = s; return }
  if (v ~ /^\{/) {
    if (match(v, "[{,][[:space:]]*path[[:space:]]*=[[:space:]]*(\"[^\"]*\"|" sq "[^" sq "]*" sq ")")) {
      p = substr(v, RSTART, RLENGTH)
      sub(/^[^=]*=[[:space:]]*/, "", p)
      path(substr(p, 2, length(p) - 2), s, k)
    } else if (mode == "uv") {
      if (match(v, "[{,][[:space:]]*workspace[[:space:]]*=")) unread(s)
    } else pkg(k, s)
    return
  }
  if (mode == "uv") { if (v ~ /^\[/) unread(s); return }
  if (unquote(v) != "") pkg(k, s)
  else unread(s)
}
{
  if (s ~ /^\[\[/) { sec = "[[]]"; next }
  if (s ~ /^\[/) {
    sec = s
    sub(/^\[[[:space:]]*/, "", sec)
    sub(/[[:space:]]*\].*$/, "", sec)
    gsub(/[[:space:]"]/, "", sec)
    gsub(sq, "", sec)
    if (sec ~ /^tool\.poetry(\.group\.[^.]+)?\.dependencies\.[^.]+$/) unread("[" sec "]")
    next
  }
  if (!match(s, /^("[^"]*"|[A-Za-z0-9_.-]+)[[:space:]]*=/)) next
  k = trim(substr(s, 1, RLENGTH - 1))
  v = trim(substr(s, RLENGTH + 1))
  gsub(/^"|"$/, "", k)
  if (sec == "project") {
    if (k == "name" && unquote(v) != "") print "name\t" unquote(v)
    else if (k == "dependencies") start_array("deps", k, v, s)
    else if (k == "dynamic") start_array("dyn", k, v, s)
    else if (k == "optional-dependencies") unread(s)
  } else if (sec == "tool.poetry") {
    if (k == "name" && unquote(v) != "") print "name\t" unquote(v)
  } else if (sec == "project.optional-dependencies" || sec == "dependency-groups") start_array("deps", k, v, s)
  else if (sec == "tool.uv.workspace" && (k == "members" || k == "exclude")) start_array(k == "members" ? "member" : "exclude", k, v, s)
  else if (sec ~ /^tool\.poetry(\.group\.[^.]+)?\.dependencies$/) named_table(k, v, s, "poetry")
  else if (sec == "tool.uv.sources") named_table(k, v, s, "uv")
}
END { if (acc != "") unread("<unterminated array: " acc_key ">") }
