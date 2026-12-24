function rule_tier() { return "IMPORTANT" }
function rule_action() {
  return "Rewrite to the positive target the prohibition implies (\"Do not use markdown\" -> \"Compose your response as smoothly flowing prose paragraphs\"). Keep a negation only where the positive form genuinely loses the constraint, and then pair it with the positive in the same sentence. The constraint must survive the edit; only its framing changes."
}
function is_absolute(p,   c1) {
  c1 = substr(p, 1, 1)
  if (c1 == "/" || c1 == "\\") return 1
  if (c1 !~ /^[A-Za-z]$/) return 0
  if (substr(p, 2, 1) != ":") return 0
  return (substr(p, 3, 1) == "/" || substr(p, 3, 1) == "\\")
}

function strip_root(p) {
  if (repo_root_pwd != "" && index(p, repo_root_pwd "/") == 1)
    return substr(p, length(repo_root_pwd) + 2)
  if (repo_root != "" && index(p, repo_root "/") == 1)
    return substr(p, length(repo_root) + 2)
  if (repo_root_alt != "" && index(p, repo_root_alt "/") == 1)
    return substr(p, length(repo_root_alt) + 2)
  return ""
}

function esc(s) {
  gsub(/\\\|/, "\001", s)
  gsub(/\|/, "\\|", s)
  gsub(/\001/, "\\|", s)
  return s
}

function yaml_implicit_typed(s,   l) {
  l = tolower(s)
  if (l ~ /^(true|false|yes|no|on|off|null|~)$/) return 1
  if (s ~ /^[+-]?[0-9]+$/) return 1
  if (s ~ /^[+-]?[0-9]*\.[0-9]+([eE][+-]?[0-9]+)?$/) return 1
  if (s ~ /^[0-9]{4}-[0-9]{2}-[0-9]{2}/) return 1
  if (s ~ /^0[xXoObB][0-9a-fA-F_]+$/) return 1
  return 0
}
function yaml_scalar(s) {
  if (s ~ /^[-?:,\[\]{}#&*!|>%@`"\x27]/ || s ~ /: / || s ~ / #/ || s ~ /^$/ || s ~ /[ \t]$/ || yaml_implicit_typed(s)) {
    gsub(/\\/, "\\\\", s)
    gsub(/"/, "\\\"", s)
    return "\"" s "\""
  }
  return s
}
function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }

function is_fence(s) { return s ~ /^---[[:space:]]*$/ }

function fm_end(file,   line, n, fmclose, result) {
  if (file in fmcache) return fmcache[file]
  n = 0; fmclose = -1
  while ((getline line < file) > 0) {
    n++
    if (n == 1) { if (!is_fence(line)) { fmclose = 0; break } ; continue }
    if (is_fence(line)) { fmclose = n; break }
  }
  result = (fmclose == -1) ? n : fmclose
  close(file)
  fmcache[file] = result
  return result
}

function descr(file,   line, n, d) {
  if (file in dcache) return dcache[file]
  d = ""; n = 0
  while ((getline line < file) > 0) {
    n++
    sub(/\r$/, "", line)
    if (n == 1 && !is_fence(line)) break
    if (n > 1 && is_fence(line)) break
    if (line ~ /^(description|when_to_use):/) d = d " " line
  }
  close(file)
  dcache[file] = d
  return d
}

function source_line(file, lno,   line, n) {
  n = 0
  while ((getline line < file) > 0) {
    n++
    if (n == lno) { sub(/\r$/, "", line); close(file); return line }
  }
  close(file)
  return ""
}

function quotes_trigger(file, text,   d, n, parts, i, q) {
  d = descr(file)
  if (d == "") return 0
  n = split(text, parts, sprintf("%c", 39))
  for (i = 2; i <= n; i += 2) {
    q = trim(parts[i])
    if (length(q) >= 4 && index(d, q) > 0) return 1
  }
  return 0
}

/^File: /          { cur_file = substr($0, 7); next }
/^Finding shape: /  { cur_shape = substr($0, 16); next }
/^Finding line: /   { cur_line = substr($0, 15); next }
/^Finding excerpt: /{ cur_excerpt = substr($0, 18); next }
/^Finding marker: / { cur_marker = substr($0, 17); next }
/^Finding tier: /   { next }
/^Summary /         { next }

/^---$/ {
  if (cur_file == "" || cur_shape == "") { reset(); next }
  nblocks++

  if (cur_shape != "negation") { declined_nocrosswalk[cur_shape]++; reset(); next }

  if (cur_line + 0 <= fm_end(cur_file)) { declined_frontmatter[cur_shape]++; reset(); next }

  text = source_line(cur_file, cur_line + 0)
  if (text == "") { declined_unreadable[cur_shape]++; reset(); next }

  if (quotes_trigger(cur_file, text)) { declined_trigger[cur_shape]++; reset(); next }

  abs = cur_file
  if (!is_absolute(abs)) abs = repo_root "/" cur_file
  if (abs ~ /(^|\/)\.\.(\/|$)/) { declined_outofrepo[cur_shape]++; reset(); next }
  loc = strip_root(abs)
  if (loc == "") { declined_outofrepo[cur_shape]++; reset(); next }

  rows[++nemit] = "| " rule_tier() " | high | " loc ":" cur_line " | docs-hygiene:audit-noise | " \
    esc("docs-hygiene/audit-noise/rule-negation-without-positive prohibition=\"" fired_marker(cur_marker, text) "\" with no positive alternative in the sentence -- " trim(cur_excerpt)) \
    " | " esc(rule_action()) " |"
  reset()
  next
}

function reset() { cur_file = ""; cur_shape = ""; cur_line = ""; cur_excerpt = ""; cur_marker = "" }

function print_declined(counts, reason,   k) {
  for (k in counts)
    printf "Declined candidates: %s count=%d reason=%s\n", k, counts[k], reason
}

function fired_marker(supplied, text,   i, pats, n, lower) {
  if (supplied != "") return supplied
  lower = tolower(text)
  n = split("never|do not|must not|should not|avoid", pats, "|")
  for (i = 1; i <= n; i++) if (index(lower, pats[i]) > 0) return pats[i]
  if (index(lower, "don") > 0) return "dont"
  return "(prohibition)"
}

END {
  printf "---\ntype: review-findings\ndate: %s\nbranch: %s\n---\n\n", date_utc, yaml_scalar(branch)
  print "## Findings"
  print ""
  print "| Rank | Tier | Confidence | Location | Surface(s) | Finding | Action |"
  print "|------|------|------------|----------|------------|---------|--------|"
  for (i = 1; i <= nemit; i++) printf "| %d %s\n", i, rows[i]
  print ""
  print "## Surfaces"
  print ""
  ran = "Ran: [docs-hygiene:audit-noise (detect.sh)]."
  if (nemit == 0) ran = ran " Returned no result: [docs-hygiene/audit-noise/rule-negation-without-positive]."
  print ran
  printf "Detect blocks read: %d. Emitted: %d.\n", nblocks, nemit
  print_declined(declined_nocrosswalk, "no-severity-crosswalk-row (human report only)")
  print_declined(declined_frontmatter, "frontmatter (body-scope fence)")
  print_declined(declined_trigger, "quoted-trigger-phrase (body-scope fence)")
  print_declined(declined_outofrepo, "outside-repo-root (Location must be repo-relative; human report only)")
  print_declined(declined_unreadable, "source-line-unreadable")
  if (carveout != "")
    printf "Declined candidates: negation count=%s reason=judgment-lane-dismissal (SKILL.md \"Dismissal grounds\")\n", carveout
}
