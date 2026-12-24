BEGIN {
  while ((getline line < idmap) > 0) {
    if (substr(line, 1, 1) == "#") continue
    split(line, idf, "\t")
    fid[idf[1]] = idf[2]
  }
  close(idmap)
}

function esc(s,    out, i, n, c, bs) {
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

function yaml_scalar(s) {
  if (s ~ /^[-?:,\[\]{}#&*!|>%@`"\x27]/ || s ~ /: / || s ~ / #/ || s ~ /^$/ || s ~ /[ \t]$/) {
    gsub(/\\/, "\\\\", s)
    gsub(/"/, "\\\"", s)
    return "\"" s "\""
  }
  return s
}

function report_declined(counts, reason,   k) {
  for (k in counts)
    printf "Declined candidates: %s count=%d reason=%s\n", k, counts[k], reason
}

{
  sub(/\r$/, "")
  is_lane = (lane_file != "" && FILENAME == lane_file)
  if (is_lane) nlane++; else nrows++
}

/^.+:[0-9]+:I[0-9]+(-[a-h])?$/ {
  id = $0; sub(/^.*:/, "", id)
  rest = $0; sub(/:[^:]*$/, "", rest)
  lno = rest; sub(/^.*:/, "", lno)
  file = rest; sub(/:[^:]*$/, "", file)

  rid = rule_id(id)
  if (rid == "") { declined_nocrosswalk[id]++; next }
  if (is_lane && !lane_rule(id)) { declined_scanner_fed[id]++; next }
  if (!is_lane && lane_rule(id)) { declined_lane_fed[id]++; next }

  if (lno + 0 <= fm_end(file)) { declined_frontmatter[id]++; next }

  text = source_line(file, lno + 0)
  if (text == "") { declined_unreadable[id]++; next }

  if (quotes_trigger(file, text)) { declined_trigger[id]++; next }

  loc = relativize_in_repo(file)
  if (loc == "") { declined_outofrepo[id]++; next }

  if (!in_rule_surfaces(id, loc)) { declined_scope[id]++; next }

  if (!($0 in fid)) { declined_identity[id]++; next }

  f = fid[$0]
  if (f in nfid) { if (nfid[f]++ == 1) collided[++ncoll] = f; next }
  nfid[f] = 1

  excerpt = trim(text)
  if (length(excerpt) > 160) excerpt = substr(excerpt, 1, 157) "..."

  tier = rule_tier(id, loc)
  k = tier_rank(tier) * 2 + (is_lane ? 1 : 0)
  bucket[k, ++nb[k]] = "| " tier " | " (is_lane ? "" : "high") " | " esc(loc) ":" lno \
    " | harness-config:audit-instructions | " \
    esc(rid " " fired_marker(id, text) " finding_id=" fid[$0] " -- " excerpt) " | " \
    esc(rule_action(id, loc, file)) " |"
  nemit++
  if (is_lane) nemit_lane++
  seen[id]++
  next
}

{
  id = $0
  sub(/^.*:/, "", id)
  if (id == "" || id !~ /^I[0-9]+(-[A-Za-z0-9]+)?$/) id = "(unparsable)"
  declined_unparsable[id]++
}

END {
  printf "---\ntype: review-findings\ndate: %s\nbranch: %s\n---\n\n", date_utc, yaml_scalar(branch)
  print "## Findings"
  print ""
  print "| Rank | Tier | Confidence | Location | Surface(s) | Finding | Action |"
  print "|------|------|------------|----------|------------|---------|--------|"
  rank = 0
  for (k = 0; k <= 5; k++)
    for (i = 1; i <= nb[k]; i++) printf "| %d %s\n", ++rank, bucket[k, i]
  print ""
  print "## Surfaces"
  print ""
  how = ""
  if (have_scan != "") how = "instruction-scan.sh --body-only"
  if (lane_file != "") {
    lane_ids = ""
    for (i = 1; i <= nrules; i++)
      if (lane_rule(rule_order[i])) lane_ids = lane_ids (lane_ids == "" ? "" : ", ") rule_order[i]
    how = how (how == "" ? "" : "; ") "model lanes: " lane_ids
  }
  ran = "Ran: [harness-config:audit-instructions (" how ")]."
  zero = ""
  for (i = 1; i <= nrules; i++) {
    id = rule_order[i]
    if (!(id in seen) && (lane_rule(id) ? lane_file : have_scan) != "")
      zero = zero (zero == "" ? "" : ", ") rule_id(id)
  }
  if (zero != "") ran = ran " Returned no result: [" zero "]."
  print ran
  printf "Scan rows read: %d. Emitted: %d.\n", nrows, nemit
  if (lane_file != "")
    printf "Lane rows read: %d. Emitted from lanes: %d.\n", nlane, nemit_lane
  for (i = 1; i <= ncoll; i++)
    printf "Identity collisions: finding_id=%s count=%d (reported once; no suppression carries forward)\n", collided[i], nfid[collided[i]]
  report_declined(declined_nocrosswalk, "no-severity-crosswalk-row (human report only)")
  report_declined(declined_scanner_fed, "scanner-fed-rule (admitted only through --from)")
  report_declined(declined_lane_fed, "lane-fed-rule (admitted only through --from-lane)")
  report_declined(declined_scope, "outside-rule-surfaces (I31 and I33 apply to files in a skill directory and in context/, reference/, or references/ directories; I33 excludes SKILL.md)")
  report_declined(declined_identity, "identity-unresolved (finding-ids.sh refused the row)")
  report_declined(declined_frontmatter, "frontmatter (body-scope fence)")
  report_declined(declined_trigger, "quoted-trigger-phrase (body-scope fence)")
  report_declined(declined_outofrepo, "outside-repo-root (Location must be repo-relative; human report only)")
  report_declined(declined_unreadable, "source-line-unreadable")
  report_declined(declined_unparsable, "unparsable-row")
  if (carveout != "")
    printf "Declined candidates: I28 count=%s reason=criteria-carve-out (model lane; see reference/criteria.md I28)\n", carveout
  if (residency != "")
    printf "Declined candidates: count=%s reason=residency-unresolved (RESIDENCY-UNRESOLVED in the human report; no applicable edit)\n", residency
}
