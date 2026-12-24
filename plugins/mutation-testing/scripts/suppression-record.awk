BEGIN { entry_indent = -1 }
function unquote(v,   f, l) {
  if (length(v) >= 2) {
    f = substr(v, 1, 1)
    l = substr(v, length(v), 1)
    if ((f == "\"" && l == "\"") || (f == "'" && l == "'"))
      return substr(v, 2, length(v) - 2)
  }
  return v
}
function clean(v) {
  sub(/^[ \t]+/, "", v)
  sub(/[ \t]+$/, "", v)
  return unquote(v)
}
function err(msg) {
  if (entry_open) printf "X%s%s\n", tab, msg
  else printf "F%s%s\n", tab, msg
}
function flush_site() {
  if (!site_open) return
  site_open = 0
  if (site_surface == "") { err("a site carries no surface"); return }
  if (best_v < 0) { err("site " site_surface " carries no anchor/v<N>"); return }
  printf "S%s%s%s%s\n", tab, site_surface, tab, best_anchor
}
function open_site() {
  flush_site()
  site_open = 1; site_surface = ""; best_anchor = ""; best_v = -1
}
function close_entry() {
  flush_site()
  in_sites = 0
  entry_open = 0
}
function site_key(k, v,   n) {
  if (k == "surface") { site_surface = v; return }
  if (k ~ /^anchor\/v[0-9]+$/) {
    n = k; sub(/^anchor\/v/, "", n); n = n + 0
    if (n > best_v) { best_v = n; best_anchor = v }
    return
  }
  err("site key " k " is not surface or anchor/v<N>")
}
function scalar(body,   p, k, v) {
  p = index(body, ":")
  if (p == 0) { err("line is not a key: value pair: " body); return }
  k = substr(body, 1, p - 1)
  v = clean(substr(body, p + 1))
  sub(/[ \t]+$/, "", k)
  if (index(k, tab) || index(v, tab)) { err("a tab inside key " k); return }
  if (in_sites) { site_key(k, v); return }
  if (k == "sites") { in_sites = 1; sites_indent = cur_indent; return }
  printf "K%s%s%s%s\n", tab, k, tab, v
}
{
  line = $0
  sub(/\r$/, "", line)
  if (line ~ /^[ \t]*$/) next
  if (line ~ /^[ \t]*```/) next
  if (line ~ /^[ \t]*#/) next
  cur_indent = match(line, /[^ ]/) - 1
  body = substr(line, cur_indent + 1)
  if (substr(body, 1, 1) == "\t") { err("tab indentation is not YAML"); next }

  if (!found) {
    if (cur_indent == 0 && body ~ mapping) {
      found = 1
      if (body ~ inline) done = 1
    }
    next
  }
  if (done) next
  if (cur_indent == 0) { close_entry(); done = 1; next }

  if (entry_indent < 0) entry_indent = cur_indent
  if (cur_indent < entry_indent) { err("indentation below the entry level"); next }

  if (cur_indent == entry_indent) {
    close_entry()
    if (body !~ /^[^ :]+:[ \t]*$/) { printf "F%s%s\n", tab, "entry key is not <finding_id>:  " body; next }
    id = body; sub(/:[ \t]*$/, "", id)
    entry_open = 1
    printf "E%s%s\n", tab, id
    next
  }

  if (!entry_open) { err("content before any entry"); next }

  if (in_sites && cur_indent <= sites_indent) { flush_site(); in_sites = 0 }

  if (in_sites && body ~ /^-/) {
    open_site()
    rest = body
    sub(/^-[ \t]*/, "", rest)
    if (rest != "") scalar(rest)
    next
  }
  scalar(body)
}
END { close_entry() }
