BEGIN {
  rule("I28-a", "scan", "IMPORTANT", "", "harness-config/audit-instructions/rule-coercive-emphasis")
  rule("I28-b", "scan", "IMPORTANT", "", "harness-config/audit-instructions/rule-blanket-tool-default")
  rule("I29-a", "scan", "IMPORTANT", "description-restatement", "harness-config/audit-instructions/rule-description-restatement")
  rule("I29-b", "scan", "IMPORTANT", "sibling-section-restatement", "harness-config/audit-instructions/rule-sibling-restatement")
  rule("I30", "lane", "IMPORTANT", "stamp-without-recheck-trigger", "harness-config/audit-instructions/rule-trigger-less-stamp")
  rule("I31", "lane", "IMPORTANT", "migration-relative-phrasing", "harness-config/audit-instructions/rule-migration-relative-phrasing")
  rule("I32", "lane", "IMPORTANT", "", "harness-config/audit-instructions/rule-route-to-absent-skill")
  rule("I33", "lane", "SUGGESTION", "spoke-self-description", "harness-config/audit-instructions/rule-spoke-self-description")
}

function rule(id, source, tier_name, shape, full_id) {
  rule_order[++nrules] = id
  rule_source[id] = source
  rule_tiers[id] = tier_name
  rule_shape[id] = shape
  rule_ids[id] = full_id
}

function rule_id(id) { return (id in rule_ids) ? rule_ids[id] : "" }
function lane_rule(id) { return rule_source[id] == "lane" }

function rule_tier(id, loc) {
  return (id == "I32" && loc ~ /^plugins\//) ? "CRITICAL" : rule_tiers[id]
}

function tier_rank(t) { return (t == "CRITICAL") ? 0 : (t == "IMPORTANT") ? 1 : 2 }

function changelog_of(loc,   c) {
  if (loc ~ /^plugins\/[^\/]+\//) {
    c = loc
    sub(/^plugins\//, "", c)
    sub(/\/.*$/, "", c)
    return "plugins/" c "/CHANGELOG.md"
  }
  return "CHANGELOG.md"
}

function hub_of(file, loc,   base, h, probe, probe_line) {
  base = (length(file) >= length(loc) && substr(file, length(file) - length(loc) + 1) == loc) \
    ? substr(file, 1, length(file) - length(loc)) : (repo_root_pwd != "" ? repo_root_pwd : repo_root) "/"
  h = loc
  while (sub(/\/?[^\/]+$/, "", h) && h != "") {
    probe = base h "/SKILL.md"
    if ((getline probe_line < probe) >= 0) { close(probe); return h "/SKILL.md" }
  }
  return ""
}

function rule_action(id, loc, file,   hub) {
  if (id == "I28-a")
    return "Downgrade the emphasis, never the directive: restate as normal conditional phrasing (\"Use this tool when ...\"). The directive must survive the edit verbatim, apart from capitalization forced by dropping a leading wrapper; only its volume changes."
  if (id == "I28-b")
    return "Replace the blanket default with the targeted condition it stood in for (\"Use [tool] when it would ...\"). The condition is the payload; do not delete the instruction."
  if (id == "I30")
    return "Add the recheck trigger as an observable event (a release note naming the flag, a fetch no longer carrying the quoted span, a version floor moving), or point the stamp at the dated owner record that carries one. Keep the claim, its basis, and its date; the stamp stays."
  if (id == "I31")
    return "Restate the sentence as the current rule and its reason in the present tense; the rule itself survives, and only its framing against a prior version changes. Remediation target for any history worth keeping: " changelog_of(loc) ", never this spoke."
  if (id == "I32")
    return "Name the skill that exists, or describe the capability by class per the seam-phrasing convention. Keep the routing sentence; the route is repointed, never left to nowhere."
  if (id == "I33") {
    hub = hub_of(file, loc)
    return "Delete the opener that describes the role or loading of this spoke; the content below it stays. Remediation target when the index row of the hub does not already carry the loading condition: " (hub == "" ? "the surface that points at this file" : hub) ", where that condition is added."
  }
  return "Cut the body restatement. Do not edit the description, when_to_use, or any quoted trigger phrase — the always-in-context field stays; only the body copy that restates it is removed."
}

function in_rule_surfaces(id, loc) {
  if (id != "I31" && id != "I33") return 1
  if (id == "I33" && loc ~ /(^|\/)SKILL\.md$/) return 0
  return (loc ~ /(^|\/)skills\/[^\/]+\/.+/ || loc ~ /(^|\/)(context|reference|references)\/[^\/]+$/)
}

function fired_marker(id, text,   i, pats_a, pats_b, n, t) {
  if (id == "I28-a") {
    n = split("CRITICAL:|IMPORTANT:|You MUST|you MUST|MANDATORY|ALWAYS use|NEVER skip", pats_a, "|")
    for (i = 1; i <= n; i++) if (index(text, pats_a[i]) > 0) return "marker=\"" pats_a[i] "\""
    return "marker=(forced-compliance emphasis)"
  }
  if (id == "I28-b") {
    n = split("default to using|default to running|default to calling|if in doubt, use|if in doubt use|always use|use even when", pats_b, "|")
    for (i = 1; i <= n; i++) if (index(tolower(text), pats_b[i]) > 0) return "phrase=\"" pats_b[i] "\""
    return "phrase=(blanket tool default)"
  }
  if (id == "I32") {
    t = text
    if (gsub(/\/[a-z][a-z0-9-]*:[a-z][a-z0-9-]*/, "", t) + gsub(/`[a-z][a-z0-9-]*:[a-z][a-z0-9-]*`/, "", t) > 1)
      return "shape=\"route-to-absent-skill\""
    if (match(text,/\/[a-z][a-z0-9-]*:[a-z][a-z0-9-]*/))
      return "target=\"" substr(text, RSTART, RLENGTH) "\""
    if (match(text, /`[a-z][a-z0-9-]*:[a-z][a-z0-9-]*`/))
      return "target=\"" substr(text, RSTART + 1, RLENGTH - 2) "\""
    return "shape=\"route-to-absent-skill\""
  }
  return "shape=\"" rule_shape[id] "\""
}
