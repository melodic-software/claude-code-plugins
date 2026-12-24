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

function rule_tier(slug) {
  if (slug == "rule-knowledge-cutoff-disclaimer" || slug == "rule-llm-citation-artifacts" ||
      slug == "rule-chatbot-artifacts")
    return "IMPORTANT"
  return "SUGGESTION"
}
function rule_action(slug) {
  if (slug == "rule-utm-params")
    return "Strip the utm_* parameters from the URL (auto-applicable: resolution unchanged)"
  if (slug == "rule-knowledge-cutoff-disclaimer")
    return "Delete the assistant-frame sentence; check surrounding prose did not depend on it"
  if (slug == "rule-llm-citation-artifacts")
    return "Remove the generation artifact; decide whether the claim needs a real citation"
  if (slug == "rule-chatbot-artifacts")
    return "Delete the chat-turn sentence; keep any real content it carried in document register"
  if (slug == "rule-filler-phrases")
    return "Substitute per rewrite-guide.md: \"in order to\" -> \"to\", \"due to the fact that\" -> \"because\"; delete the note-phrases outright"
  if (slug == "rule-stacked-hedging")
    return "Keep the one hedge that states the real uncertainty; drop the other"
  if (slug == "rule-title-case")
    return "Rewrite the heading in sentence case; names and acronyms keep their capitals"
  if (slug == "rule-model-era-phrases")
    return "Rewrite per rewrite-guide.md model-era guidance: state the point without the stock construction"
  return "Guarded rewrite via /ai-slop:audit fix (judgment; see crosswalk row)"
}
function esc(s,    out, i, n, c, bs) {
  if (index(s, "|") == 0) return s
  out = ""
  n = length(s)
  i = 1
  while (i <= n) {
    c = substr(s, i, 1)
    if (c == "\\") {
      bs = 0
      while (i <= n && substr(s, i, 1) == "\\") { bs++; i++ }
      if (i <= n && substr(s, i, 1) == "|") {
        if (bs % 2 == 0) bs++
        while (bs--) out = out "\\"
        out = out "|"
        i++
      } else {
        while (bs--) out = out "\\"
      }
    } else if (c == "|") {
      out = out "\\|"
      i++
    } else {
      out = out c
      i++
    }
  }
  return out
}

function relativize(p) {
  if (repo_root_pwd != "" && index(p, repo_root_pwd "/") == 1)
    return substr(p, length(repo_root_pwd) + 2)
  if (repo_root != "" && index(p, repo_root "/") == 1)
    return substr(p, length(repo_root) + 2)
  if (repo_root_alt != "" && index(p, repo_root_alt "/") == 1)
    return substr(p, length(repo_root_alt) + 2)
  return p
}

function field(line, key,    v) {
  if (index(line, " " key "=") == 0) return 0
  v = line
  sub(".* " key "=", "", v)
  sub(/ .*/, "", v)
  return v + 0
}

/^Finding: / {
  line = $0
  sub(/^Finding: rule=ai-slop\/audit\//, "", line)
  ix = index(line, " excerpt=")
  if (ix == 0) next
  excerpt = substr(line, ix + 9)
  head = substr(line, 1, ix - 1)
  ix = index(head, " fired=")
  fired = substr(head, ix + 7)
  head = substr(head, 1, ix - 1)
  ix = index(head, " line=")
  lno = substr(head, ix + 6)
  head = substr(head, 1, ix - 1)
  ix = index(head, " file=")
  file = relativize(substr(head, ix + 6))
  slug = substr(head, 1, ix - 1)
  t = rule_tier(slug)
  row = "| " t " | high | " file ":" lno " | ai-slop:audit | " \
    esc("ai-slop/audit/" slug " " fired " -- " excerpt) " | " esc(rule_action(slug)) " |"
  if (t == "IMPORTANT") imp[++ni] = row
  else sug[++ns] = row
  next
}
/^Declined: / { declined_files[++ndecl] = $0; next }
/^Summary rule=/ {
  line = $0
  sub(/^Summary rule=/, "", line)
  rid = line; sub(/ .*/, "", rid)
  if (!(rid in seen)) { seen[rid] = 1; order[++nrules] = rid }
  findings[rid] += field(line, "findings")
  decl[rid] += field(line, "declined")
  decl_marker[rid] += field(line, "declined_marker")
  decl_quote[rid] += field(line, "declined_quote")
  decl_config[rid] += field(line, "declined_config")
  if (field(line, "disabled") == 1) disabled[rid] = 1
  next
}
/^Summary total: / {
  scanned += $6
  k = $9; sub(/\(/, "", k); whole_declined += k
  next
}
END {
  printf "---\ntype: review-findings\ndate: %s\nbranch: %s\n---\n\n", date_utc, yaml_scalar(branch)
  print "## Findings"
  print ""
  print "| Rank | Tier | Confidence | Location | Surface(s) | Finding | Action |"
  print "|------|------|------------|----------|------------|---------|--------|"
  rank = 0
  for (i = 1; i <= ni; i++) printf "| %d %s\n", ++rank, imp[i]
  for (i = 1; i <= ns; i++) printf "| %d %s\n", ++rank, sug[i]
  print ""
  print "## Surfaces"
  print ""
  ran = sprintf("Ran: [ai-slop:audit (detect.sh)]. Scanned: %d files in %d chunk(s); %d whole file(s) declined.", scanned, nchunks, whole_declined)
  off = ""
  zero = ""
  for (i = 1; i <= nrules; i++) {
    rid = order[i]
    if (rid in disabled) off = off (off == "" ? "" : ", ") rid
    else if (findings[rid] == 0) zero = zero (zero == "" ? "" : ", ") rid
  }
  if (off != "") ran = ran " Disabled by config: [" off "]."
  if (zero != "") ran = ran " Returned no result: [" zero "]."
  print ran
  for (i = 1; i <= nrules; i++) {
    rid = order[i]
    if (decl[rid] > 0)
      printf "Declined candidates: %s count=%d (marker=%d, quote=%d, config=%d)\n", rid, decl[rid], decl_marker[rid], decl_quote[rid], decl_config[rid]
  }
  for (i = 1; i <= ndecl; i++) print declined_files[i]
}
