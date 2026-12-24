function dir_of(p) { sub(/[^\/]*$/, "", p); return p }
function base_of(p) { sub(/.*\//, "", p); return p }
function ends(s, t) { return length(s) >= length(t) && substr(s, length(s) - length(t) + 1) == t }
function in_gen_block(p, ln,   k) {
  if (!(p in bn)) return 0
  for (k = 1; k <= bn[p]; k++)
    if (ln >= bs[p, k] && ln <= be[p, k]) return 1
  return 0
}
FILENAME == blockf {
  if ($0 == "") next
  split($0, bf, "\t")
  bn[bf[1]]++
  bs[bf[1], bn[bf[1]]] = bf[2] + 0
  be[bf[1], bn[bf[1]]] = bf[3] + 0
  next
}
FILENAME == plainf {
  if ($0 == "") next
  b = base_of($0)
  if (b ~ /^[A-Za-z0-9_.-]+$/) want[b] = 1
  else loose[b] = 1
  if (b ~ /\.py$/) { want_stem[substr(b, 1, length(b) - 3)] = 1; pl[b, ++npl[b]] = $0 }
  if (b == "__init__.py") rt[b, ++nrt[b]] = $0
  index_typescript_source($0)
  next
}
FILENAME == resf {
  if ($0 == "") next
  b = base_of($0)
  is_resolved[$0] = 1
  index_typescript_source($0)
  rt[b, ++nrt[b]] = $0
  next
}
FILENAME == allf {
  b = base_of($0)
  if (b in nrt) same[b, ++nsame[b]] = $0
  next
}
FILENAME == impf {
  i = index($0, ":")
  if (i == 0) next
  path = substr($0, 1, i - 1)
  text = substr($0, i + 1)
  sub(/#.*/, "", text)
  gsub(/[(),\\]/, " ", text)
  n = split(text, w, /[ \t]+/)
  from_line = 0; held = ""; mod = ""
  for (j = 1; j <= n; j++) {
    if (w[j] == "as") { j++; continue }
    if (w[j] == "") continue
    if (w[j] == "from") { from_line = 1; continue }
    if (w[j] == "import") { if (from_line) held = from_pkg(path, mod); continue }
    if (from_line && held == "") mod = w[j]
    m = split(w[j], comp, ".")
    for (k = 1; k <= m; k++) if (comp[k] != "") import_names(path, comp[k], held)
  }
  next
}
function from_pkg(path, m,   a, d, r) {
  d = match(m, /^\.+/) ? RLENGTH : 0
  r = substr(m, d + 1)
  gsub(/\./, "/", r)
  if (r != "") r = r "/"
  if (d == 0) return "~" r
  for (a = dir_of(path); d > 1; d--) sub(/[^\/]*\/$/, "", a)
  return "=" a r
}
function in_pkg(dt, held,   wd) {
  if (held == "") return 1
  wd = substr(held, 2)
  if (substr(held, 1, 1) == "=") return dt == wd
  return dt == wd || ends(dt, "/" wd)
}
function root_of(p) {
  if (match(p, /^(plugins|lib)\/[^\/]+\//) || match(p, /^\.github\/scripts\/[^\/]+\//))
    return substr(p, 1, RLENGTH)
  return ""
}
function print_ref(path, t,   key) {
  key = path SUBSEP t
  if (!(key in rhit)) { rhit[key] = 1; print "r\t" path "\t" t }
}
function keep_exec(path, name,   key) {
  key = path SUBSEP name
  if (!(key in kept)) order[++nkept] = key
  kept[key] = 1
}
function import_names(path, c, held,   b, k, r) {
  b = c ".py"
  r = root_of(path)
  if (c in want_stem) for (k = 1; k <= npl[b]; k++)
    if ((r == "" || index(pl[b, k], r) == 1) && in_pkg(dir_of(pl[b, k]), held)) {
      keep_exec(path, b)
      break
    }
  if (b in nrt) for (k = 1; k <= nrt[b]; k++)
    if (rt[b, k] != path && in_pkg(dir_of(rt[b, k]), held) && nearest_module(path, rt[b, k], "")) {
      print_ref(path, rt[b, k])
    }
  b = "__init__.py"
  if (b in nrt) for (k = 1; k <= nrt[b]; k++)
    if (rt[b, k] != path && pkg_of(rt[b, k]) == c && in_pkg(parent_of(rt[b, k]), held) &&
      nearest_module(path, rt[b, k], c)) {
      print_ref(path, rt[b, k])
    }
}
function pkg_of(p) { p = dir_of(p); sub(/\/$/, "", p); return base_of(p) }
function parent_of(p) { p = dir_of(p); sub(/[^\/]*\/$/, "", p); return p }
function uniq_suffix(t,   n, pa, k, j, suf, b, i, o, clash) {
  n = split(t, pa, "/")
  b = pa[n]
  for (k = 2; k <= n; k++) {
    suf = pa[n - k + 1]
    for (j = n - k + 2; j <= n; j++) suf = suf "/" pa[j]
    clash = 0
    for (i = 1; i <= nsame[b]; i++) {
      o = same[b, i]
      if (o != t && (o == suf || ends(o, "/" suf))) { clash = 1; break }
    }
    if (!clash) return suf
  }
  return ""
}
function resolves(namer, pt, t,   u, a, i, b, rel) {
  a = dir_of(namer)
  if (a == dir_of(t)) return 1
  b = base_of(t)
  if (!index(pt, "/")) {
    if (a != "" && index(t, a) != 1) return 0
    for (i = 1; i <= nsame[b]; i++)
      if (same[b, i] != t && (a == "" || index(same[b, i], a) == 1)) return 0
    return 1
  }
  if (!(t in usuf)) usuf[t] = uniq_suffix(t)
  u = usuf[t]
  if (u != "" && (pt == u || ends(pt, "/" u))) return 1
  for (; a != ""; sub(/[^\/]*\/$/, "", a)) {
    if (index(t, a) != 1) continue
    rel = substr(t, length(a) + 1)
    if (index(rel, "/") && (pt == rel || ends(pt, "/" rel))) return 1
  }
  return 0
}
function nearest_module(namer, t, pkg,   a, b, i, n, hit, r) {
  b = base_of(t)
  r = root_of(namer)
  for (a = dir_of(namer); ; sub(/[^\/]*\/$/, "", a)) {
    n = 0; hit = 0
    for (i = 1; i <= nsame[b]; i++)
      if ((a == "" || index(same[b, i], a) == 1) && (pkg == "" || pkg_of(same[b, i]) == pkg)) {
        n++; if (same[b, i] == t) hit = 1
      }
    if (n > 0) return n == 1 && hit
    if (a == r) return 0
  }
}
function runs_or_loads(name, n,   j) {
  if (exec_line) return 1
  for (j = 1; j <= n; j++) if (ends(ptok[j], "/" name)) return 1
  return 0
}
function keep(path, name, n) {
  key = path SUBSEP name
  if (!(key in kept)) { kept[key] = 0; order[++nkept] = key }
  if (!kept[key] && runs_or_loads(name, n)) kept[key] = 1
}
function index_typescript_source(source,   specifier) {
  specifier = js_specifier(source)
  if (specifier == "") return
  source_of[specifier, ++nsource_of[specifier]] = source
  source_of[source, ++nsource_of[source]] = source
}
function join_path(dir, relative) {
  while (match(relative, /^\.\.?\//)) {
    if (RLENGTH == 3) sub(/[^\/]*\/$/, "", dir)
    relative = substr(relative, RLENGTH + 1)
  }
  return dir relative
}
function keep_typescript_sources(path, text,   specifier, source, k) {
  while (match(text, /["'`]\.\.?\/[^"'`]+\.[cm]?[jt]sx?["'`]/)) {
    specifier = substr(text, RSTART + 1, RLENGTH - 2)
    text = substr(text, RSTART + RLENGTH)
    specifier = join_path(dir_of(path), specifier)
    sub(/\.jsx$/, ".js", specifier)
    for (k = 1; k <= nsource_of[specifier]; k++) {
      source = source_of[specifier, k]
      if (source == path) continue
      if (source in is_resolved) print_ref(path, source)
      else keep_exec(path, base_of(source))
    }
  }
}
function comment_only(path, text) {
  if (path ~ /\.[cm]?[jt]sx?$/)
    return text ~ /^[ \t]*(\/\/|\/\*|\*([ \t\/]|$))/ && text !~ /@import|import\(/
  if (text ~ /^[ \t]*#[ \t]*shellcheck[ \t]+source=/) return 0
  return text ~ /^[ \t]*#/
}
function code_part(text,   n, k, c, q, prev) {
  n = length(text); q = ""; prev = " "
  for (k = 1; k <= n; k++) {
    c = substr(text, k, 1)
    if (q == "\"" && c == "\\") { k++; prev = "x"; continue }
    if (q != "") { if (c == q) q = ""; prev = c; continue }
    if (c == "\"" || c == "'") q = c
    else if (c == "#" && (prev == " " || prev == "\t") &&
      substr(text, k) !~ /^#[ \t]*shellcheck[ \t]+source=/)
      return substr(text, 1, k - 1)
    prev = c
  }
  return text
}
{
  i = index($0, ":")
  if (i == 0) next
  path = substr($0, 1, i - 1)
  rest = substr($0, i + 1)
  j = index(rest, ":")
  if (j == 0) next
  lineno = substr(rest, 1, j - 1) + 0
  if (in_gen_block(path, lineno)) next
  text = substr(rest, j + 1)
  if (comment_only(path, text)) next
  if (path ~ /\.[cm]?[jt]sx?$/) keep_typescript_sources(path, text)
  if (index(text, "#") && (path ~ /\.(sh|bash|ps1|psm1)$/ || (path ~ /\.py$/ && text !~ /^[ \t]*(import|from)[ \t]/)))
    text = code_part(text)
  if (path ~ /\.(sh|bash)$/) gsub(/>>?[ \t]*("[^"]*"|[^ \t;|&()<>]+)/, "", text)
  exec_line = text ~ /(^|[^A-Za-z0-9_.-])(bash|sh|zsh|python3?|node|deno|pwsh|powershell|uv|npx|source|subprocess|Popen|check_output|check_call|spawn[A-Za-z0-9_]*|exec[A-Za-z0-9_]*|execa|child_process|Start-Process|Invoke-Expression)([^A-Za-z0-9_-]|$)/
  np = split(text, ptok, /[^A-Za-z0-9_.\/-]+/)
  for (j = 1; j <= np; j++) {
    sub(/\.+$/, "", ptok[j])
    sub(/^[-+=?]+/, "", ptok[j])
    b = base_of(ptok[j])
    if (!(b in nrt)) continue
    for (k = 1; k <= nrt[b]; k++)
      if (rt[b, k] != path && resolves(path, ptok[j], rt[b, k])) {
        print_ref(path, rt[b, k])
      }
  }
  n = split(text, tok, /[^A-Za-z0-9_.-]+/)
  for (j = 1; j <= n; j++) {
    t = tok[j]
    if (t == "") continue
    if (t in want) { keep(path, t, np); continue }
    sub(/\.+$/, "", t)
    if (t in want) { keep(path, t, np); continue }
    sub(/^[-+=?.]+/, "", t)
    if (t in want) keep(path, t, np)
  }
  for (name in loose)
    if (index(text, name) > 0) keep_exec(path, name)
}
END {
  for (k = 1; k <= nkept; k++) {
    split(order[k], kv, SUBSEP)
    print "p\t" kv[1] "\t" kv[2] "\t" kept[order[k]]
  }
}
