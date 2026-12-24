BEGIN { ID_RE = "^[A-Z][A-Za-z]?[A-Za-z]?[0-9]+[A-Za-z0-9]*" }
function flush_phase() {
  if (in_phase && !phase_sanity) missing_sanity = missing_sanity " " phase_name
}
function collect_ids(text, id_re, seen, order,    n, id) {
  while (match(text, id_re)) {
    id = substr(text, RSTART, RLENGTH)
    text = substr(text, RSTART + RLENGTH)
    n++
    if (!(id in seen)) { order[++order[0]] = id; seen[id] = 1 }
  }
  return n + 0
}
function item_text(line) {
  sub(/^ ?[-*+][ \t]+/, "", line)
  sub(/^\[[ xX]\][ \t]+/, "", line)
  sub(/^[*_]+/, "", line)
  return line
}
function close_b() {
  if (b_open && !b_cites) b_nocite = b_nocite " " b_open_id
  b_open = 0
}
{ sub(/\r$/, "") }
indented_fence($0) || in_fence { next }
/^#+[ \t]/ {
  heading = $0
  close_b()
  in_table = 0
  in_ac = (tolower(heading) ~ /^#+[ \t]+acceptance criteria[ \t:]*$/)
  in_behavior = 0
  if (heading ~ /^##[ \t]+Plan([ \t]*:.*)?[ \t]*$/) { in_plan = 1; plan_h3 = 0 }
  else if (heading ~ /^##?[ \t]/) in_plan = 0
  if (heading ~ /^###[ \t]/) {
    if (in_plan && heading ~ /^###[ \t]+Behavior[ \t]*$/) {
      behavior_heads++
      in_behavior = 1
      if (!plan_h3) behavior_first = 1
    }
    if (in_plan) plan_h3 = 1
  }
  if (heading ~ /^###[ \t]+Phase[ \t]+([0-9]+(\.[0-9]+)?[A-Za-z]?|[IVXLC]+)[ \t]*:/) {
    flush_phase()
    phases++
    in_phase = 1
    phase_sanity = 0
    phase_id = heading
    sub(/^###[ \t]+Phase[ \t]+/, "", phase_id)
    sub(/[ \t]*:.*/, "", phase_id)
    if (!(phase_id in phase_pos)) phase_pos[phase_id] = phases
    phase_name = heading
    sub(/^###[ \t]+/, "", phase_name)
    sub(/[ \t]*:.*/, "", phase_name)
    gsub(/[ \t]+/, "-", phase_name)
    trimmed = heading
    sub(/[ \t]+$/, "", trimmed)
    if (trimmed !~ /\[(TODO|DOING|DONE)([ \t]+-[^]]*)?\]$/) untagged = untagged " " phase_name
  } else if (heading ~ /^(#|##|###)[ \t]/) {
    flush_phase()
    in_phase = 0
  }
  if (tolower(heading) ~ /blast[- ]radius/) { blast_open = 4; if (heading ~ /(LOW|MEDIUM|HIGH|CRITICAL)/) blast_level = 1 }
  next
}
/^[ \t]*([-*+][ \t]+)?\*\*Planned breakage:\*\*/ {
  breakages++
  breakage_line[breakages] = NR
  breakage_phase[breakages] = in_phase ? phases : 0
  text = $0
  sub(/^[ \t]*([-*+][ \t]+)?\*\*Planned breakage:\*\*[ \t]*/, "", text)
  breakage_text[breakages] = text
}
in_ac && /^ ?[-*+][ \t]+/ {
  text = item_text($0)
  if (match(text, /^AC[0-9]+/) && substr(text, RLENGTH + 1, 1) !~ /[A-Za-z0-9]/) {
    id = substr(text, 1, RLENGTH)
    if (id in ac_def) ac_dup = ac_dup " " id
    else { ac_n++; ac_order[ac_n] = id; ac_def[id] = 1 }
  } else if (tolower(text) !~ /^none([^a-z]|$)/) ac_noid = ac_noid " " NR
}
in_phase && /^[ \t]*([-*+][ \t]+)?\*\*Satisfies:\*\*/ {
  text = $0
  sub(/^[ \t]*([-*+][ \t]+)?\*\*Satisfies:\*\*/, "", text)
  collect_ids(text, "AC[0-9]+", sat, sat_order)
}
in_behavior && b_open {
  if ($0 ~ /^[ \t]+[^ \t]/ && $0 !~ /^[ \t]*([-*+][ \t]+|(\*\*)?Process criteria:)/) b_cites += collect_ids($0, "AC[0-9]+", b_cited, bc_order)
  else if ($0 ~ /[^ \t]/) close_b()
}
in_behavior && /^ ?[-*+][ \t]+/ {
  text = item_text($0)
  if (match(text, /^B[0-9]+/) && substr(text, RLENGTH + 1, 1) !~ /[A-Za-z0-9]/) {
    id = substr(text, 1, RLENGTH)
    text = substr(text, RLENGTH + 1)
    if (id in b_def) b_dup = b_dup " " id
    else { b_n++; b_order[b_n] = id; b_def[id] = 1 }
    b_open = 1
    b_open_id = id
    b_cites = collect_ids(text, "AC[0-9]+", b_cited, bc_order)
  }
}
in_behavior && /^[ \t]*([-*+][ \t]+)?(\*\*)?Process criteria:/ {
  text = $0
  sub(/^[ \t]*([-*+][ \t]+)?(\*\*)?Process criteria:/, "", text)
  collect_ids(text, "AC[0-9]+", proc, proc_order)
}
in_phase && /^[ \t]*([-*+][ \t]+)?\*\*Delivers:\*\*/ {
  text = $0
  sub(/^[ \t]*([-*+][ \t]+)?\*\*Delivers:\*\*/, "", text)
  collect_ids(text, "B[0-9]+", deliv, deliv_order)
}
{
  if (in_phase && $0 ~ /Sanity Check/) phase_sanity = 1
  if ($0 ~ /^[ \t]*\|[ \t]*Decision[ \t]*\|[ \t]*What it changes/) { in_table = 1; decisions_table = 1; next }
  if (in_table && $0 !~ /^[ \t]*\|/) in_table = 0
  if (in_table) {
    if ($0 !~ /^[ \t]*\|[ \t:|-]*$/) {
      decision_rows++
      cell = $0
      sub(/^[ \t]*\|[ \t]*/, "", cell)
      sub(/[ \t]*\|.*/, "", cell)
      sub(/^[*_`\[ \t]+/, "", cell)
      if (match(cell, ID_RE)) row_id[substr(cell, RSTART, RLENGTH)] = 1
    }
    next
  }
  rest = $0
  while (match(rest, /\[(EXEC-SHAPE|FALLBACK)([^]A-Za-z][^]]*)?\]/)) {
    tag = substr(rest, RSTART, RLENGTH)
    rest = substr(rest, RSTART + RLENGTH)
    tagged++
    inner = tag
    sub(/^\[(EXEC-SHAPE|FALLBACK)/, "", inner)
    sub(/\]$/, "", inner)
    sub(/^[ \t]+/, "", inner)
    if (match(inner, ID_RE)) tag_id[substr(inner, RSTART, RLENGTH)] = 1
    else { bare_n++; bare_tag[bare_n] = NR ":" tag }
  }
  if (tolower($0) ~ /^[ \t*_-]*blast[- ]radius[ \t*_]*:/) { blast_open = 1; if ($0 ~ /(LOW|MEDIUM|HIGH|CRITICAL)/) blast_level = 1 }
  else if (blast_open > 0 && $0 ~ /[^ \t]/) { if ($0 ~ /(LOW|MEDIUM|HIGH|CRITICAL)/) blast_level = 1; blast_open-- }
}
function breakage_reason(i,    text, target) {
  if (breakage_phase[i] == 0) return "outside-phase"
  text = breakage_text[i]
  if (text !~ /^(build|tests|lint)[ \t]/) return "kind"
  sub(/^[a-z]+/, "", text)
  if (!match(text, /^[ \t]+red[ \t]+until[ \t]+Phase[ \t]+([0-9]+(\.[0-9]+)?[A-Za-z]?|[IVXLC]+)/)) return "until"
  target = substr(text, RSTART, RLENGTH)
  sub(/.*Phase[ \t]+/, "", target)
  text = substr(text, RSTART + RLENGTH)
  if (text !~ /^[ \t]+for[ \t]+[^ \t:].*:[ \t]+[^ \t]/) return "for"
  if (breakage_phase[i] == phases) return "last-phase"
  if (!(target in phase_pos)) return "missing-phase"
  if (phase_pos[target] <= breakage_phase[i]) return "not-later"
  return ""
}
END {
  flush_phase()
  close_b()
  for (i = 1; i <= breakages; i++) {
    reason = breakage_reason(i)
    if (reason != "") breakage_invalid = breakage_invalid " " breakage_line[i] ":" reason
  }
  printf "breakages=%d\n", breakages
  printf "breakage_invalid=%s\n", breakage_invalid
  printf "phases=%d\n", phases
  printf "untagged=%s\n", untagged
  printf "missing_sanity=%s\n", missing_sanity
  printf "tagged=%d\n", tagged
  printf "decisions_table=%d\n", decisions_table
  printf "decision_rows=%d\n", decision_rows
  printf "blast_level=%d\n", blast_level
  for (id in tag_id) {
    have_tag_id = 1
    if (id in row_id) mapped++
    else no_row = no_row " " id
  }
  if (have_tag_id) for (id in row_id) if (!(id in tag_id)) no_tag = no_tag " " id
  printf "mapped=%d\n", mapped
  printf "id_without_row=%s\n", no_row
  printf "row_without_tag=%s\n", no_tag
  for (i = 1; i <= bare_n; i++) printf "bare_tag=%s\n", bare_tag[i]
  for (i = 1; i <= ac_n; i++) {
    if (ac_order[i] in sat) ac_mapped++
    else ac_unmapped = ac_unmapped " " ac_order[i]
  }
  for (i = 1; i <= sat_order[0]; i++) if (!(sat_order[i] in ac_def)) ac_unknown = ac_unknown " " sat_order[i]
  printf "ac_ids=%d\n", ac_n
  printf "ac_cited=%d\n", sat_order[0]
  printf "ac_mapped=%d\n", ac_mapped
  printf "ac_unmapped=%s\n", ac_unmapped
  printf "ac_unknown=%s\n", ac_unknown
  printf "ac_noid=%s\n", ac_noid
  printf "ac_dup=%s\n", ac_dup
  for (i = 1; i <= bc_order[0]; i++) {
    if (!(bc_order[i] in ac_def)) b_unknown = b_unknown " " bc_order[i]
    else if (bc_order[i] in proc) b_both = b_both " " bc_order[i]
  }
  for (i = 1; i <= proc_order[0]; i++) if (!(proc_order[i] in ac_def) && !(proc_order[i] in b_cited)) b_unknown = b_unknown " " proc_order[i]
  for (i = 1; i <= ac_n; i++) if (!(ac_order[i] in b_cited) && !(ac_order[i] in proc)) b_uncited = b_uncited " " ac_order[i]
  for (i = 1; i <= b_n; i++) if (!(b_order[i] in deliv)) b_undelivered = b_undelivered " " b_order[i]
  for (i = 1; i <= deliv_order[0]; i++) if (!(deliv_order[i] in b_def)) b_unknown_deliv = b_unknown_deliv " " deliv_order[i]
  printf "behavior_heads=%d\n", behavior_heads
  printf "behavior_first=%d\n", behavior_first
  printf "b_n=%d\n", b_n
  printf "b_dup=%s\n", b_dup
  printf "b_nocite=%s\n", b_nocite
  printf "b_unknown=%s\n", b_unknown
  printf "b_uncited=%s\n", b_uncited
  printf "b_both=%s\n", b_both
  printf "b_undelivered=%s\n", b_undelivered
  printf "b_unknown_deliv=%s\n", b_unknown_deliv
}
