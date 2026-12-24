function skip_ws(s) {
  sub(/^[[:space:]]+/, "", s)
  return s
}
function js_string(s,   q, n, i, ch, acc) {
  JS_END = 0; JS_TEMPLATE = 0
  q = substr(s, 1, 1)
  if (q != "\"" && q != "\047" && q != "`") return ""
  n = length(s); acc = ""
  for (i = 2; i <= n; i++) {
    ch = substr(s, i, 1)
    if (ch == "\\") {
      i++
      ch = substr(s, i, 1)
      if (ch == "\n") continue
      if (ch == "n") ch = "\n"
      else if (ch == "t") ch = "\t"
      else if (ch == "x") { i += 2; ch = "?" }
      else if (ch == "u") {
        if (substr(s, i + 1, 1) == "{") {
          while (i < n && substr(s, i, 1) != "}") i++
        } else i += 4
        ch = "?"
      }
      acc = acc ch
      continue
    }
    if (q == "`" && ch == "$" && substr(s, i + 1, 1) == "{") JS_TEMPLATE = 1
    if (ch == q) { JS_END = i + 1; return acc }
    acc = acc ch
  }
  return ""
}
function js_value(s,   acc, part) {
  JS_PARTIAL = 0; JS_TPL = 0
  s = skip_ws(s)
  acc = js_string(s)
  while (1) {
    if (!JS_END) { JS_PARTIAL = 1; break }
    if (JS_TEMPLATE) JS_TPL = 1
    s = skip_ws(substr(s, JS_END))
    if (substr(s, 1, 1) != "+") {
      if (s != "" && s !~ /^([,}]|\/[\/*])/) JS_PARTIAL = 1
      break
    }
    s = skip_ws(substr(s, 2))
    part = js_string(s)
    if (JS_END) acc = acc part
  }
  return acc
}
function js_field(k,   s, n, i, ch, q, bc, lc, depth, expect) {
  JS_FOUND = 0; JS_PARTIAL = 0; JS_TPL = 0
  s = ""
  for (i = 1; i <= WN; i++) s = s (i > 1 ? "\n" : "") WL[i]
  n = length(s); q = ""; bc = 0; lc = 0; depth = 0; expect = 1
  for (i = 1; i <= n; i++) {
    ch = substr(s, i, 1)
    if (lc) { if (ch == "\n") lc = 0; continue }
    if (bc) { if (ch == "*" && substr(s, i + 1, 1) == "/") { bc = 0; i++ }; continue }
    if (q != "") {
      if (ch == "\\") i++
      else if (ch == q) q = ""
      continue
    }
    if (ch ~ /[[:space:]]/) continue
    if (ch == "/" && substr(s, i + 1, 1) == "/") { lc = 1; i++; continue }
    if (ch == "/" && substr(s, i + 1, 1) == "*") { bc = 1; i++; continue }
    if (depth == 0 && expect && match(substr(s, i), "^" k "[[:space:]]*:")) {
      JS_FOUND = 1
      return js_value(substr(s, i + RLENGTH))
    }
    expect = 0
    if (ch == "\"" || ch == "\047" || ch == "`") q = ch
    else if (ch == "{" || ch == "[" || ch == "(") depth++
    else if (ch == "}" || ch == "]" || ch == ")") depth--
    else if (ch == "," && depth == 0) expect = 1
  }
  return ""
}
function meta_close(s,   n, i, ch) {
  n = length(s)
  for (i = 1; i <= n; i++) {
    ch = substr(s, i, 1)
    if (MS_BC) { if (ch == "*" && substr(s, i + 1, 1) == "/") { MS_BC = 0; i++ }; continue }
    if (MS_Q != "") {
      if (ch == "\\") i++
      else if (ch == MS_Q) MS_Q = ""
      continue
    }
    if (ch == "\"" || ch == "\047" || ch == "`") { MS_Q = ch; continue }
    if (ch == "/" && substr(s, i + 1, 1) == "/") return 0
    if (ch == "/" && substr(s, i + 1, 1) == "*") { MS_BC = 1; i++; continue }
    if (ch == "{" || ch == "[" || ch == "(") MS_DEPTH++
    else if (ch == "}" || ch == "]" || ch == ")") { if (--MS_DEPTH < 0) return i }
  }
  return 0
}
