#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml .github/actions/pr-require-checks/select-tests/action.yml .github/actions/pr-require-checks/verify-scope/action.yml .github/capabilities/pr-checks/plan-test-lanes.ts .github/capabilities/pr-checks/check-ordered-skips.ts .github/scripts/pr-require-checks/shard-toolchains.sh .github/scripts/pr-require-checks/trace-changed-suites.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/pr-require-checks.yml"
SELECT_WORKFLOW="$ROOT/.github/actions/pr-require-checks/select-tests/action.yml"
VERIFY_WORKFLOW="$ROOT/.github/actions/pr-require-checks/verify-scope/action.yml"
PLAN_SCRIPT="$ROOT/.github/capabilities/pr-checks/plan-test-lanes.ts"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

step="$(awk '/^      - name: Check each skipped lane against scope$/ { on = 1; print; next }
  on && /^      - / { exit }
  on { print }' "$WORKFLOW")"
awk '/^        run: \|$/ { on = 1; next }
  on && /^          / { print substr($0, 11); next }
  on && /^[[:blank:]]*$/ { print ""; next }
  on { exit }' <<<"$step" >"$TMP_ROOT/body.sh"

if [[ ! -s "$TMP_ROOT/body.sh" ]]; then
  fail "no 'Check each skipped lane against scope' step with a run: | body in $WORKFLOW"
  test_harness::report
  exit 1
fi
for line in "id: lanes" "LANES: \${{ toJSON(needs) }}" "if: \${{ !cancelled() }}"; do
  if [[ "$step" == *"$line"* ]]; then ok "step carries '$line'"; else fail "step lost '$line'"; fi
done
# shellcheck disable=SC2016 # a workflow literal to match, not a shell expansion
if grep -q 'results: \${{ steps.lanes.outputs.results }}' "$WORKFLOW"; then
  ok "the aggregate reads the checked results"
else
  fail "the aggregate does not read steps.lanes.outputs.results"
fi

lanes() {
  printf '{"select-tests":{"result":"%s","outputs":{"run_bash":"%s","run_python":"%s","run_node":"%s","run_shell":"%s"}},' "$1" "$2" "$3" "$4" "${8-true}"
  printf '"lint-repo":{"result":"success","outputs":{}},"lint-shell":{"result":"%s","outputs":{}},' "${9-success}"
  printf '"test-bash":{"result":"%s","outputs":{}},"test-python":{"result":"%s","outputs":{}},' "$5" "$6"
  printf '"test-node":{"result":"%s","outputs":{}}}' "$7"
}

expect() {
  local out rc got
  : >"$TMP_ROOT/out"
  out="$(LANES="$4" GITHUB_OUTPUT="$TMP_ROOT/out" bash -e "$TMP_ROOT/body.sh" 2>&1)" && rc=0 || rc=$?
  got="$(sed -n 's/^results=//p' "$TMP_ROOT/out")"
  if [[ "$2" == nonzero && "$rc" -ne 0 && -z "$got" ]]; then
    ok "$1"
  elif [[ "$2" == nonzero || "$rc" -ne "$2" ]]; then
    fail "$1: expected rc=$2 got rc=$rc out='$out'"
  elif [[ "$got" != "$3" ]]; then
    fail "$1: expected results '$3' got '$got'"
  else
    ok "$1"
  fi
}

expect "lanes with no work skip and pass" 0 "success success success success success success" \
  "$(lanes success false false false skipped skipped skipped false skipped)"
expect "a lane that ran keeps its result" 0 "success success failure failure success success" \
  "$(lanes success true false false failure skipped skipped true failure)"
expect "a skip where scope said work stays skipped" 0 "success success skipped skipped success success" \
  "$(lanes success true false false skipped skipped skipped true skipped)"
expect "a skip behind a failed scope stays skipped" 0 "failure success skipped skipped skipped skipped" \
  "$(lanes failure false false false skipped skipped skipped false skipped)"
expect "an empty row is not 'false'" 0 "success success skipped skipped skipped skipped" \
  "$(lanes success "" "" "" skipped skipped skipped "" skipped)"
expect "a skipped lane that is not test-<x> or lint-shell stays skipped" 0 "success skipped success success success success" \
  "$(lanes success false false false skipped skipped skipped | sed 's/"lint-repo":{"result":"success"/"lint-repo":{"result":"skipped"/')"
expect "lint-repo does not borrow a run_repo row" 0 "success skipped success success success success" \
  "$(lanes success false false false skipped skipped skipped | sed 's/"lint-repo":{"result":"success"/"lint-repo":{"result":"skipped"/; s/"run_shell"/"run_repo":"false","run_shell"/')"
expect "a contract-only run passes every skip through" 0 "skipped skipped skipped skipped skipped skipped" \
  "$(lanes skipped "" "" "" skipped skipped skipped "" skipped | sed 's/"lint-repo":{"result":"success"/"lint-repo":{"result":"skipped"/')"
expect "unreadable lanes fail and write no results" nonzero "" "not json"

check_tests() {
  printf '{"select-tests":{"result":"%s","outputs":{"run_check_tests":"%s","run_tests":"false"}},' "$1" "$2"
  printf '"check-plugins":{"result":"%s","outputs":{}},"check-tests":{"result":"%s","outputs":{}}}' "${4-success}" "$3"
}
expect "check-tests skipped beside a diff base passes" 0 "success success success" \
  "$(check_tests success false skipped)"
expect "check-tests skipped with no diff base stays skipped" 0 "success success skipped" \
  "$(check_tests success true skipped)"
expect "check-tests that ran keeps its failure" 0 "success success failure" \
  "$(check_tests success true failure)"
expect "check-tests with an empty row stays skipped" 0 "success success skipped" \
  "$(check_tests success "" skipped)"
expect "check-tests skipped behind a failed scope stays skipped" 0 "failure success skipped" \
  "$(check_tests failure false skipped)"
expect "check-plugins does not borrow a row" 0 "success skipped success" \
  "$(check_tests success false skipped skipped | sed 's/"check-tests":{"result":"skipped"/"check-tests":{"result":"success"/; s/"run_tests"/"run_plugins":"false","run_check_plugins":"false","run_tests"/')"

audit() {
  printf '{"select-tests":{"result":"%s","outputs":{%s}},"lint-repo":{"result":"%s","outputs":{}},' "$1" "$2" "${4-success}"
  printf '"pr-audit-workflows":{"result":"%s","outputs":{}},"test-bash":{"result":"%s","outputs":{}},"verify-test-scope":{"result":"%s","outputs":{}}}' "$3" "${5-success}" "${6-success}"
}
expect "pr-audit-workflows skipped where workflows did not change passes" 0 "success success success success success" \
  "$(audit success '"run_workflows":"false"' skipped)"
expect "pr-audit-workflows skipped where workflows changed stays skipped" 0 "success success skipped success success" \
  "$(audit success '"run_workflows":"true"' skipped)"
for result in failure cancelled; do
  expect "pr-audit-workflows keeps its $result" 0 "success success $result success success" \
    "$(audit success '"run_workflows":"false"' "$result")"
done
expect "pr-audit-workflows with an empty row stays skipped" 0 "success success skipped success success" \
  "$(audit success '"run_workflows":""' skipped)"
expect "pr-audit-workflows with no row stays skipped" 0 "success success skipped success success" \
  "$(audit success '' skipped)"
for result in failure cancelled; do
  expect "pr-audit-workflows skipped behind a $result scope stays skipped" 0 "$result success skipped success success" \
    "$(audit "$result" '"run_workflows":"false"' skipped)"
done
expect "lint-repo does not borrow run_workflows" 0 "success skipped success success success" \
  "$(audit success '"run_workflows":"false"' success skipped)"
expect "test-bash keeps its run_bash row beside pr-audit-workflows" 0 "success success success success success" \
  "$(audit success '"run_workflows":"false","run_bash":"false"' skipped success skipped)"
expect "test-bash does not borrow run_workflows" 0 "success success success skipped success" \
  "$(audit success '"run_workflows":"false","run_bash":"true"' skipped success skipped)"
expect "verify-test-scope skipped where run_selection is false passes" 0 "success success success success success" \
  "$(audit success '"run_workflows":"false","run_selection":"false"' skipped success success skipped)"
expect "verify-test-scope skipped where run_selection is true stays skipped" 0 "success success success success skipped" \
  "$(audit success '"run_workflows":"false","run_selection":"true"' skipped success success skipped)"
expect "verify-test-scope does not borrow run_workflows" 0 "success success success success skipped" \
  "$(audit success '"run_workflows":"false"' skipped success success skipped)"

# shellcheck disable=SC2016 # a workflow literal to match, not a shell expansion
for line in "&& needs.select-tests.outputs.run_check_tests == 'true' }}" \
  "&& needs.select-tests.outputs.run_workflows == 'true' }}" \
  "&& needs.select-tests.outputs.run_selection == 'true' }}" \
  "&& needs.select-tests.outputs.run_hook_budget_windows == 'true' }}"; do
  if grep -qF -- "$line" "$WORKFLOW"; then ok "the workflow carries '$line'"; else fail "the workflow lost '$line'"; fi
done
expect "check-hook-budget-windows skipped where run_hook_budget_windows is false passes" 0 "success success" \
  '{"select-tests":{"result":"success","outputs":{"run_hook_budget_windows":"false"}},"check-hook-budget-windows":{"result":"skipped","outputs":{}}}'
expect "check-hook-budget-windows skipped where run_hook_budget_windows is true stays skipped" 0 "success skipped" \
  '{"select-tests":{"result":"success","outputs":{"run_hook_budget_windows":"true"}},"check-hook-budget-windows":{"result":"skipped","outputs":{}}}'
# shellcheck disable=SC2016 # a workflow literal to match, not a shell expansion
if grep -qF -- "    value: \${{ steps.base.outputs.ref == '' }}" "$SELECT_WORKFLOW" && grep -qF -- "  run_check_tests:" "$SELECT_WORKFLOW"; then
  ok "select-tests carries run_check_tests output"
else
  fail "select-tests lost run_check_tests output"
fi
if grep -qF -- 'node .github/capabilities/pr-checks/plan-test-lanes.ts' "$SELECT_WORKFLOW" &&
  grep -qF -- 'scripts/plan-test-lanes.sh' "$PLAN_SCRIPT"; then
  ok "select-tests plans lanes via plan-test-lanes.ts -> scripts/plan-test-lanes.sh"
else
  fail "select-tests lost plan-test-lanes invocation"
fi

shard_step="$(awk '/^  - name: Shard the listed suites$/ { on = 1; next }
  on && /^  - / { exit }
  on { print }' "$SELECT_WORKFLOW")"
awk '/^    run: \|$/ { on = 1; next }
  on && /^      / { print substr($0, 7); next }
  on { exit }' <<<"$shard_step" >"$TMP_ROOT/shards.sh"
per_shard="$(sed -n 's/^      PER_SHARD: \([0-9][0-9]*\)$/\1/p' <<<"$shard_step")"
max_shards="$(sed -n 's/^      MAX_SHARDS: \([0-9][0-9]*\)$/\1/p' <<<"$shard_step")"
shards_for() {
  : >"$TMP_ROOT/shards.out"
  SUITES="$(jq -nc --argjson n "$1" '[range($n) | "s\(.).test.sh"]')" PER_SHARD="$per_shard" MAX_SHARDS="$max_shards" \
  GITHUB_OUTPUT="$TMP_ROOT/shards.out" bash -e "$TMP_ROOT/shards.sh" >/dev/null 2>&1 &&
    sed -n 's/^list=//p' "$TMP_ROOT/shards.out" | jq -c '[length, .[0], .[-1]]'
}
shard_plan=""
for count in 1 3 8 9 128 129 197 2400; do shard_plan+="$count:$(shards_for "$count") "; done
want_plan="1:[1,0,0] 3:[1,0,0] 8:[1,0,0] 9:[2,0,1] 128:[16,0,15] 129:[16,0,15] 197:[16,0,15] 2400:[16,0,15] "
if [[ "$shard_plan" == "$want_plan" ]]; then
  ok "select-tests plans one leg per 8 listed suites, at most 16 legs: 3 suites get 1 leg, 197 get 16"
else
  fail "the shard step planned [$shard_plan], want [$want_plan]"
fi
for line in "      TRACE_SHARDS: \${{ needs.select-tests.outputs.selection_shards }}" \
  "        shard: \${{ fromJSON(needs.select-tests.outputs.selection_shards || '[0]') }}"; do
  if grep -qxF -- "$line" "$WORKFLOW"; then ok "verify-test-scope carries '$line'"; else fail "verify-test-scope lost '$line'"; fi
done
if grep -qxF -- "      name: selection-trace-\${{ github.run_id }}-\${{ github.run_attempt }}-\${{ strategy.job-index }}" "$VERIFY_WORKFLOW"; then
  ok "verify-test-scope carries selection-trace artifact name"
else
  fail "verify-test-scope lost selection-trace artifact name"
fi
verify_at="$(grep -nxF "  verify-test-scope:" "$WORKFLOW" | cut -d: -f1)"
trace_at="$(grep -nxF "  - name: Trace the changed suites" "$VERIFY_WORKFLOW" | cut -d: -f1)"
if [[ -n "$verify_at" && -n "$trace_at" ]] && ! grep -qF "Trace the changed suites" "$ROOT/.github/actions/pr-require-checks/test-bash/action.yml"; then
  ok "Trace the changed suites lives inside verify-test-scope, outside test-bash"
else
  fail "Trace the changed suites (line ${trace_at:-none}) is not inside verify-test-scope (line ${verify_at:-none}) outside test-bash"
fi

trace_step="$(awk '/^  - name: Trace the changed suites$/ { on = 1; next }
  on && /^  - / { exit }
  on { print }' "$VERIFY_WORKFLOW")"
trace_script="$ROOT/.github/scripts/pr-require-checks/trace-changed-suites.sh"
# shellcheck disable=SC2016 # a workflow literal to match, not a shell expansion
if grep -qF "bash .github/scripts/pr-require-checks/trace-changed-suites.sh" <<<"$trace_step" &&
  ! grep -qE 'exit 0|\|\| true' <<<"$trace_step" &&
  grep -qE 'selection-audit\.sh trace --strict --shard "\$SHARD/\$shards" .*--budget [0-9]+' "$trace_script" &&
  [[ "$(grep -v '^[[:space:]]*$' "$trace_script" | tail -n1)" == 'exit "$rc"' ]] &&
  ! grep -qE 'exit 0|\|\| true' "$trace_script"; then
  ok "verify-test-scope traces its shard with --strict and a --budget, and exits with the trace's own status"
else
  fail "verify-test-scope's trace step lost --strict, --shard, its --budget or its closing exit \"\$rc\": [$trace_step]"
fi

test_harness::report
