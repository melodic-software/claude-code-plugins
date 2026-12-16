#!/usr/bin/env bash
# test-scope: .github/actions/run-platform-lane/* scripts/test-windows-plan.txt .github/workflows/pr-test-platforms.yml
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
RUNNER="$ROOT/.github/actions/run-platform-lane/run.sh"
PLAN="$ROOT/scripts/test-windows-plan.txt"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

all_steps="$(awk '!/^[[:blank:]]*(#|$)/ { print $2 }' "$PLAN" | LC_ALL=C sort -u | jq -R . | jq -s -c .)"
lanes="$(awk '!/^[[:blank:]]*(#|$)/ { print $1 }' "$PLAN" | LC_ALL=C sort -u)"

for lane in $lanes; do
  expected="$(awk -v l="$lane" '!/^[[:blank:]]*(#|$)/ && $1 == l { n++ } END { print n + 0 }' "$PLAN")"
  out="$(cd "$ROOT" && LANE="$lane" STEPS_JSON="$all_steps" RUN_PLATFORM_LANE_DRY_RUN=1 bash "$RUNNER" 2>&1)"
  if [[ "$out" == *"run-platform-lane: executed ${expected} step(s) in ${lane}"* ]]; then
    ok "$lane dispatches all $expected planned step(s) cleanly"
  else
    fail "$lane dispatch mismatch (expected $expected): $out"
  fi
done

unknown_rc=0
(cd "$ROOT" && LANE="test-windows-rename-1" STEPS_JSON='["unknown.bin"]' RUN_PLATFORM_LANE_DRY_RUN=1 bash "$RUNNER" >/dev/null 2>&1) || unknown_rc=$?
if [[ "$unknown_rc" -eq 0 ]]; then
  ok "unplanned keys outside the lane are ignored cleanly"
else
  fail "unexpected exit $unknown_rc on unrelated step key"
fi

test_harness::report
