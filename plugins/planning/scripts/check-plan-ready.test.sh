#!/usr/bin/env bash
# test-scope: plugins/planning/scripts/lib/fence.awk
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/check-plan-ready.sh"

# shellcheck source=../lib/test-pass-fail.sh
source "$SCRIPT_DIR/../lib/test-pass-fail.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

NOT_STARTED_TAG="[TO""DO]"

ready_plan() {
  sed "s/@NOT_STARTED@/$NOT_STARTED_TAG/; s/@LEVEL@/${1:-LOW}/" <<'EOF'
## Brief
Add a retry to the fetch helper.

## Plan

### Phase 1: Retry once @NOT_STARTED@
- Wrap `fetch` in one retry.
- **Sanity Check:** `npm test -- fetch` exits 0.

## Blast radius
@LEVEL@: one helper and its callers.

Reviewer: ran (blast radius MEDIUM or higher)

## Handoff to implementation
Approval: attended: approved by the owner on 2026-12-01
EOF
}

ledger() {
  printf '# /interview Checklist\n\n## Open-question register\n\n- Q1 | %s | round 1 | Retry how often? | once\n' "$1"
}

run() {
  local label="$1" want="$2" pattern="$3" out got
  shift 3
  out="$(bash "$SUT" "$@" 2>&1)"
  got=$?
  if [[ "$got" -ne "$want" ]]; then
    fail "$label (want exit $want, got $got)"
    printf '%s\n' "$out" | sed 's/^/       /' >&2
  elif ! grep -qE -- "$pattern" <<<"$out"; then
    fail "$label (exit $got as wanted, but no /$pattern/ in output)"
    printf '%s\n' "$out" | sed 's/^/       /' >&2
  else
    pass "$label"
  fi
}

run "--help exits 0" 0 'Readiness gate' --help
run "no argument exits 2" 2 'PLAN.md path is required'
run "a missing file exits 2" 2 'not a file' "$TMP/missing.md"

mkdir -p "$TMP/ready" "$TMP/medium"
ready_plan >"$TMP/ready/PLAN.md"
ledger answered >"$TMP/ready/interview-checklist.md"
run "a plan meeting all four criteria is ready" 0 '^ready=yes$' "$TMP/ready/PLAN.md"
run "the ledger beside the plan is read" 0 '^criterion=open-questions status=pass ledger=.*interview-checklist\.md registered=1 open=0' "$TMP/ready/PLAN.md"

ready_plan MEDIUM >"$TMP/medium/PLAN.md"
run "a MEDIUM plan whose review ran is ready" 0 '^criterion=review status=pass blast=MEDIUM reviewer=not-skipped$' "$TMP/medium/PLAN.md"

ready_plan | grep -v '^Approval:' >"$TMP/no-approval.md"
run "no Approval line fails the approval criterion" 1 '^criterion=approval status=fail ' "$TMP/no-approval.md"
run "the approval failure is named on the verdict" 1 '^ready=no failing=approval$' "$TMP/no-approval.md"

ready_plan | sed 's/^Approval: .*/Approval: TBD/' >"$TMP/tbd-approval.md"
run "a TBD Approval value fails the approval criterion" 1 '^ready=no failing=approval$' "$TMP/tbd-approval.md"

mkdir -p "$TMP/open"
ready_plan >"$TMP/open/PLAN.md"
ledger open >"$TMP/open/interview-checklist.md"
run "an open question fails the open-questions criterion" 1 '^criterion=open-questions status=fail .* open=1 ' "$TMP/open/PLAN.md"
run "the open-questions failure is named on the verdict" 1 '^ready=no failing=open-questions$' "$TMP/open/PLAN.md"

ledger open >"$TMP/elsewhere.md"
run "--ledger names a ledger kept elsewhere" 1 '^ready=no failing=open-questions$' --ledger "$TMP/elsewhere.md" "$TMP/ready/PLAN.md"
run "a plan with no ledger passes open-questions" 0 '^criterion=open-questions status=pass ledger=none$' "$TMP/medium/PLAN.md"

ready_plan | grep -v 'Sanity Check' >"$TMP/no-sanity.md"
run "a failing outcome check fails the outcome criterion and names its criterion" 1 '^criterion=outcome status=fail failed=sanity-checks ' "$TMP/no-sanity.md"
run "the outcome failure is named on the verdict" 1 '^ready=no failing=outcome$' "$TMP/no-sanity.md"

for level in MEDIUM HIGH CRITICAL; do
  ready_plan "$level" | sed 's/^Reviewer: ran .*/**Reviewer:** skipped (verification light)/' >"$TMP/skipped-$level.md"
  run "blast radius $level with Reviewer: skipped fails the review criterion" 1 "^criterion=review status=fail blast=$level reviewer=skipped " "$TMP/skipped-$level.md"
done
run "the review failure is named on the verdict" 1 '^ready=no failing=review$' "$TMP/skipped-HIGH.md"

ready_plan LOW | sed 's/^Reviewer: ran .*/Reviewer: skipped (blast radius LOW, no trigger)/' >"$TMP/skipped-low.md"
run "blast radius LOW with Reviewer: skipped is ready" 0 '^criterion=review status=pass blast=LOW reviewer=skipped$' "$TMP/skipped-low.md"

{
  ready_plan MEDIUM
  printf '\n```\nReviewer: skipped (quoted example)\n```\n'
} >"$TMP/fenced-skip.md"
run "a Reviewer: skipped line inside a code fence does not count" 0 '^criterion=review status=pass blast=MEDIUM reviewer=not-skipped$' "$TMP/fenced-skip.md"

ready_plan | grep -v '^Approval:' | sed 's/^Reviewer: ran .*/Reviewer: skipped (none)/; s/^LOW:/HIGH:/' >"$TMP/two-fail.md"
run "every failing criterion is named, not only the first" 1 '^ready=no failing=approval,review$' "$TMP/two-fail.md"

if grep -qF 'outcome_sh" --approval-only' "$SUT"; then
  pass "the approval criterion delegates to check-plan-outcome.sh --approval-only"
else
  fail "the approval criterion delegates to check-plan-outcome.sh --approval-only"
fi

mkdir -p "$TMP/partial"
cp -R "$SUT" "$SCRIPT_DIR/lib" "$TMP/partial/"
partial_out="$(bash "$TMP/partial/check-plan-ready.sh" --help 2>&1)"
partial_exit=$?
if [[ "$partial_exit" -eq 2 && "$partial_out" == "error: cannot read $TMP/partial/blast-radius.awk; reinstall the planning plugin" ]]; then
  pass "a copy without its awk program refuses to run and names it"
else
  fail "a copy without its awk program refuses to run and names it (exit $partial_exit, output: $partial_out)"
fi

printf '\n'
if [[ "$fails" -eq 0 ]]; then
  printf 'All check-plan-ready tests passed.\n'
  exit 0
fi
printf '%d check-plan-ready test(s) failed.\n' "$fails" >&2
exit 1
