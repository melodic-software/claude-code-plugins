#!/usr/bin/env bash
# Exit 0 = every criterion passes
# Exit 1 = at least one criterion fails
# Exit 2 = usage or environment error (missing or unreadable file, ...)

set -uo pipefail

usage() {
  cat <<'TXT'
Mechanical outcome gate for a drafted PLAN.md: checks the criteria decidable off the file.

Usage: bash check-plan-outcome.sh [--approval-only] <PLAN.md>
  --approval-only  check only that a non-placeholder `Approval:` line exists
  --help           print this help

Exit 0 every criterion passes; 1 one fails; 2 usage or environment error.

Criteria: phases, status-tags, sanity-checks, decisions, blast-radius, portable-paths,
  planned-breakage, criteria, behaviors (rules: /planning:plan SKILL.md Step 4.7).

Output (stdout, greppable): one criterion=<name> status=<pass|fail> ... line per criterion,
each failing path hit as path-hit=<line>:<text> (at most 20, then path-hit-truncated=<n>),
then phases=<n> status=<ok|fail>. --approval-only prints criterion=approval status=<pass|fail>.
TXT
}

die() {
  echo "error: $1" >&2
  exit 2
}

# shellcheck source=lib/fence.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/fence.sh" || die "could not load lib/fence.sh beside this script"

plan=""
approval_only=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --approval-only)
      approval_only=1
      shift
      ;;
    -*)
      die "unknown option: $1"
      ;;
    *)
      [[ -z "$plan" ]] || die "exactly one PLAN.md path is expected"
      plan="$1"
      shift
      ;;
  esac
done

[[ -n "$plan" ]] || die "a PLAN.md path is required (see --help)"
[[ -f "$plan" ]] || die "not a file: $plan"
[[ -r "$plan" ]] || die "not readable: $plan"

if [[ "$approval_only" -eq 1 ]]; then
  value="$(
    tr -d '\r' <"$plan" |
      awk "$fence_awk"'
        indented_fence($0) || in_fence { next }
        { print }
      ' |
      sed -nE 's/^[[:space:]]*(\*\*)?Approval:(\*\*)?[[:space:]]*(.*[^[:space:]])?[[:space:]]*$/\3/p' |
      grep -vE '^(<.*>|[Tt][Bb][Dd]\.?)?$' | head -n 1
  )"
  if [[ -n "$value" ]]; then
    echo "criterion=approval status=pass"
    exit 0
  fi
  echo "criterion=approval status=fail (no 'Approval:' line with a recorded value; empty, placeholder and TBD do not count)"
  exit 1
fi

structural="$(
  awk "$fence_awk"'
    BEGIN { ID_RE = "^[A-Z][A-Za-z]?[A-Za-z]?[0-9]+[A-Za-z0-9]*" }
    function flush_phase() {
      if (in_phase && !phase_sanity) missing_sanity = missing_sanity " " phase_name
    }
    # Adds each new id in text to order, whose [0] is the count, and returns how many ids text holds.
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
    # A behavior item stays open over its indented continuation lines, so a cite
    # wrapped onto a later line counts; no-cite is decided when the item closes.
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
      # A plan with only bare tags passes: a row that merely starts like an id (S3, UTF8) is not one.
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
  ' "$plan"
)" || die "could not parse: $plan"

phases="" untagged="" missing_sanity=""
tagged="" decisions_table="" decision_rows="" mapped="" id_without_row="" row_without_tag=""
blast_level="" breakages="" breakage_invalid=""
ac_ids="" ac_cited="" ac_mapped="" ac_unmapped="" ac_unknown="" ac_noid="" ac_dup=""
behavior_heads="" behavior_first="" b_n="" b_dup="" b_nocite="" b_unknown="" b_uncited=""
b_both="" b_undelivered="" b_unknown_deliv=""
while IFS= read -r line; do
  [[ "$line" == bare_tag=* ]] || printf -v "${line%%=*}" '%s' "${line#*=}"
done <<<"$structural"

commas() {
  local items="${1# }"
  printf '%s' "${items// /,}"
}

add_items() {
  [[ -n "$2" ]] || return 0
  detail+=" $1=$(commas "$2")"
  verdict=fail
}

failed=0
report() {
  printf 'criterion=%s status=%s %s\n' "$1" "$2" "$3"
  [[ "$2" == pass ]] || failed=1
}

if [[ "$phases" -ge 1 ]]; then
  report phases pass "count=$phases"
else
  report phases fail "count=0 (no '### Phase N:' heading outside a code fence)"
fi

if [[ -z "$untagged" ]]; then
  report status-tags pass "untagged=none"
else
  report status-tags fail "untagged=${untagged# }"
fi

if [[ "$phases" -ge 1 && -z "$missing_sanity" ]]; then
  report sanity-checks pass "missing=none"
elif [[ "$phases" -lt 1 ]]; then
  report sanity-checks fail "missing=no-phases"
else
  report sanity-checks fail "missing=${missing_sanity# }"
fi

if [[ "$tagged" -eq 0 ]]; then
  report decisions pass "tagged=0"
elif [[ "$decisions_table" -eq 1 && "$decision_rows" -ge 1 ]]; then
  verdict=pass
  detail="tagged=$tagged rows=$decision_rows mapped=$mapped"
  add_items id-without-row "$id_without_row"
  add_items row-without-tag "$row_without_tag"
  report decisions "$verdict" "$detail"
elif [[ "$decisions_table" -eq 1 ]]; then
  report decisions fail "tagged=$tagged rows=0 (the Decision table has no row)"
else
  report decisions fail "tagged=$tagged (no '| Decision | What it changes' table)"
fi

printf '%s\n' "$structural" | sed -n 's/^bare_tag=\(.*\)$/warning=bare-tag line \1 (no id, so it maps to no row)/p'

if [[ "$blast_level" -eq 1 ]]; then
  report blast-radius pass "level=named"
else
  report blast-radius fail "level=missing (no Blast radius line naming LOW, MEDIUM, HIGH or CRITICAL)"
fi

if [[ -z "$breakage_invalid" ]]; then
  report planned-breakage pass "declarations=$breakages"
else
  report planned-breakage fail "invalid=$(commas "$breakage_invalid")"
fi

if [[ "$ac_ids" -eq 0 && "$ac_cited" -eq 0 ]]; then
  report criteria pass "ids=0"
  if [[ -n "$ac_noid" ]]; then
    printf 'warning=criteria-without-ids count=%s (no acceptance criterion carries an AC<n> id, so none is traced to a phase)\n' "$(wc -w <<<"$ac_noid" | tr -d ' ')"
  fi
else
  verdict=pass
  detail="ids=$ac_ids mapped=$ac_mapped"
  add_items unmapped "$ac_unmapped"
  add_items unknown "$ac_unknown"
  add_items without-id "$ac_noid"
  add_items duplicate "$ac_dup"
  report criteria "$verdict" "$detail"
fi

if [[ "$ac_ids" -eq 0 ]]; then
  report behaviors pass "ids=0"
  printf 'warning=behaviors-without-criterion-ids (no acceptance criterion carries an AC<n> id, so no behavior is traced to one)\n'
elif [[ "$behavior_heads" -eq 0 ]]; then
  report behaviors fail "list=missing (no '### Behavior' heading opens '## Plan')"
else
  verdict=pass
  detail="behaviors=$b_n ids=$ac_ids"
  if [[ "$behavior_first" -ne 1 ]]; then
    detail+=" list=not-first"
    verdict=fail
  fi
  add_items duplicate "$b_dup"
  add_items no-cite "$b_nocite"
  add_items unknown-cite "$b_unknown"
  add_items uncited "$b_uncited"
  add_items cited-and-process "$b_both"
  add_items undelivered "$b_undelivered"
  add_items unknown-delivers "$b_unknown_deliv"
  report behaviors "$verdict" "$detail"
fi

readonly max_path_hits=20

path_hits="$(
  tr -d '\r' <"$plan" |
    grep -nE '(^|[^A-Za-z])[A-Za-z]:[\\/]|(^|[^A-Za-z0-9_./-])/(Users|home)/[A-Za-z0-9_]' |
    grep -v '<!-- path-example -->'
)"
if [[ -z "$path_hits" ]]; then
  report portable-paths pass "hits=0"
else
  total_hits="$(printf '%s\n' "$path_hits" | wc -l | tr -d ' ')"
  report portable-paths fail "hits=$total_hits"
  printf '%s\n' "$path_hits" | head -n "$max_path_hits" | sed 's/^/path-hit=/'
  if [[ "$total_hits" -gt "$max_path_hits" ]]; then
    printf 'path-hit-truncated=%s\n' "$((total_hits - max_path_hits))"
  fi
fi

status=ok
[[ "$failed" -eq 0 ]] || status=fail
printf 'phases=%s status=%s\n' "$phases" "$status"
exit "$failed"
