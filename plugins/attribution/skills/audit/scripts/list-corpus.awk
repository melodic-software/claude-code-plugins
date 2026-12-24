function glob_re(g,    out, n, i, j, c) {
  out = ""
  n = length(g)
  for (i = 1; i <= n; i++) {
    c = substr(g, i, 1)
    if (c == "*") {
      out = out ".*"
    } else if (c == "?") {
      out = out "."
    } else if (c == "\\" && i < n) {
      i++
      out = out lit(substr(g, i, 1))
    } else if (c == "[") {
      j = i + 1
      if (substr(g, j, 1) == "!" || substr(g, j, 1) == "^") j++
      if (substr(g, j, 1) == "]") j++
      while (j <= n && substr(g, j, 1) != "]") {
        if (substr(g, j, 2) == "[:" && index(substr(g, j + 2), ":]") > 0) {
          j += index(substr(g, j + 2), ":]") + 2
        }
        j++
      }
      if (j > n) {
        out = out lit(c)
      } else {
        c = substr(g, i + 1, j - i - 1)
        if (substr(c, 1, 1) == "!") c = "^" substr(c, 2)
        out = out "[" c "]"
        i = j
      }
    } else {
      out = out lit(c)
    }
  }
  return out
}
function lit(c) {
  return index("\\^$.|+(){}[]", c) > 0 ? "\\" c : c
}
function glob_match(path, k) {
  if (path == pat[k] || path ~ re[k]) return 1
  return (k in bare_re) && path ~ bare_re[k]
}
function compile(k, g) {
  pat[k] = g
  re[k] = "^" glob_re(g) "$"
  if (substr(g, 1, 3) == "**/") bare_re[k] = "^" glob_re(substr(g, 4)) "$"
}
function decline(p, reason) {
  if (!(p in decl_count)) {
    decl_order[++ndecl] = p
    decl_count[p] = 0
    decl_reason[p] = reason
  }
  decl_count[p]++
  declined++
}
function json_str(s,    out, i, c) {
  if (s !~ /[\\"\001-\037]/) return "\"" s "\""
  out = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    out = out (c in esc ? esc[c] : c)
  }
  return "\"" out "\""
}
function json_array(items, n,    i, out) {
  if (n == 0) return "[]"
  out = "["
  for (i = 1; i <= n; i++) out = out (i > 1 ? "," : "") "\n    " items[i]
  return out "\n  ]"
}
BEGIN {
  for (k = 1; k < 32; k++) esc[sprintf("%c", k)] = sprintf("\\u%04x", k)
  esc["\\"] = "\\\\"; esc["\""] = "\\\""; esc["\t"] = "\\t"; esc["\r"] = "\\r"
  compile(0, ENVIRON["LC_VENDOR_GLOB"])
  nglobs = split(ENVIRON["LC_GLOBS"], globs, "\n")
  split(ENVIRON["LC_REASONS"], reasons, "\n")
  for (k = 1; k <= nglobs; k++) compile(k, globs[k])
  scoped = ENVIRON["LC_SCOPED"] == "1"
  default_off = ENVIRON["LC_DEFAULT_OFF"] == "1"
  base = ENVIRON["LC_DEFAULT_BASE"]
}
FILENAME == ARGV[1] {
  slot = (FNR - 1) % 3
  if (slot == 0) attr_path = $0
  else if (slot == 2 && ($0 == "set" || $0 == "true")) vendored[attr_path] = 1
  next
}
{
  exists = substr($0, 1, 1) == "1"
  candidate = substr($0, 3)
  if (candidate !~ /\.md$/) { decline(candidate, "not markdown"); next }
  if (!exists) { decline(candidate, "path does not exist"); next }
  if (glob_match(candidate, 0)) { decline(pat[0], ENVIRON["LC_VENDOR_REASON"]); next }
  if (candidate in vendored) { decline(ENVIRON["LC_ATTR_PATTERN"], ENVIRON["LC_ATTR_REASON"]); next }
  subject = candidate
  if (scoped) {
    if (default_off) subject = ""
    else if (base != "" && index(candidate, base "/") == 1) subject = substr(candidate, length(base) + 2)
  }
  if (subject != "") {
    for (k = 1; k <= nglobs; k++) {
      if (globs[k] != "" && glob_match(subject, k)) {
        decline(globs[k], reasons[k])
        next
      }
    }
  }
  files[++nfiles] = json_str(candidate)
}
END {
  for (i = 1; i <= ndecl; i++) {
    p = decl_order[i]
    items[i] = "{\"path_pattern\": " json_str(p) ", \"count\": " decl_count[p] ", \"reason\": " json_str(decl_reason[p]) "}"
  }
  printf "{\n"
  printf "  \"target\": %s,\n", json_str(ENVIRON["LC_TARGET"])
  printf "  \"root\": %s,\n", json_str(ENVIRON["LC_ROOT"])
  printf "  \"files\": %s,\n", json_array(files, nfiles)
  printf "  \"declined\": %s,\n", json_array(items, ndecl)
  printf "  \"counts\": {\"considered\": %d, \"included\": %d, \"declined\": %d}\n", nfiles + declined, nfiles, declined
  printf "}\n"
}
