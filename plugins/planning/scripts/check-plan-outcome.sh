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

script_dir="$(dirname "${BASH_SOURCE[0]}")"
for program in lib/fence.awk unfenced-lines.awk; do
  [[ -r "$script_dir/$program" ]] || die "cannot read $script_dir/$program; reinstall the planning plugin"
done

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
      awk -f "$script_dir/lib/fence.awk" -f "$script_dir/unfenced-lines.awk" |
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
  awk -f "$script_dir/lib/fence.awk" -f "$script_dir/plan-outcome.awk" -- "$plan"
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
