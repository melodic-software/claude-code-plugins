#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml .github/actions/pr-require-checks/select-tests/action.yml .github/actions/pr-require-checks/verify-scope/action.yml .github/capabilities/pr-checks/plan-test-lanes.ts .github/scripts/pr-require-checks/shard-toolchains.sh .github/scripts/pr-require-checks/trace-changed-suites.sh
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

report_step="$(awk '/^      - name: Aggregate lane results$/ { on = 1; print; next }
  on && /^      - / { exit }
  on { print }' "$WORKFLOW")"

# shellcheck disable=SC2016 # workflow literals to match, not shell expansions
for needle in \
  "uses: melodic-software/ci-workflows/.github/actions/pr-require-checks/report-ci-status@main" \
  "id: report" \
  'if: ${{ !cancelled() }}' \
  '"needs-status":' \
  '"scope-outputs":' \
  '"scope-map":' \
  '"lint-shell":"run_shell"' \
  '"test-bash":"run_bash"' \
  '"test-python":"run_python"' \
  '"test-node":"run_node"' \
  '"check-tests":"run_check_tests"' \
  '"verify-test-scope":"run_selection"' \
  '"check-hook-budget-windows":"run_hook_budget_windows"'; do
  if [[ "$report_step" == *"$needle"* ]]; then
    ok "report-ci-status step carries '$needle'"
  else
    fail "report-ci-status step lost '$needle'"
  fi
done

if opt_err=$(
  node - "$WORKFLOW" <<'JS' 2>&1
const fs = require("node:fs");
const wf = fs.readFileSync(process.argv[2], "utf8");
const ciStart = wf.indexOf("\n  ci-status:\n");
const ciBlock = wf.slice(ciStart);
const needsMatch = /\n    needs:\n((?:      - [^\n]+\n)+)/.exec(ciBlock);
if (!needsMatch) { console.error("ci-status.needs block missing"); process.exit(1); }
const ciNeeds = [...needsMatch[1].matchAll(/^      - ([a-z0-9-]+)$/gm)].map((m) => m[1]).sort();
const optLine = /^          options-json:[ \t]*\$\{\{[ \t]*format\('((?:[^']|'')*)',[ \t]*(.+)\)[ \t]*\}\}$/m.exec(ciBlock);
if (!optLine) { console.error("options-json format(...) line missing"); process.exit(1); }
const tmpl = optLine[1].replace(/''/g, "'");
const args = [];
let depth = 0, cur = "", inStr = false;
for (let i = 0; i < optLine[2].length; i += 1) {
  const ch = optLine[2][i];
  if (ch === "'" && optLine[2][i - 1] !== "\\") inStr = !inStr;
  else if (!inStr && ch === "(") depth += 1;
  else if (!inStr && ch === ")") depth -= 1;
  else if (!inStr && depth === 0 && ch === ",") { args.push(cur.trim()); cur = ""; continue; }
  cur += ch;
}
if (cur.trim()) args.push(cur.trim());
const rendered = tmpl
  .replace(/\{\{/g, "{")
  .replace(/\}\}/g, "}")
  .replace(/\{(\d+)\}/g, (_, idx) => {
    const a = args[Number(idx)];
    if (!a) { console.error(`placeholder {${idx}} has no format argument`); process.exit(1); }
    return JSON.stringify(a);
  });
const parsed = JSON.parse(rendered);
const needsStatusKeys = Object.keys(parsed["needs-status"]).sort();
if (JSON.stringify(needsStatusKeys) !== JSON.stringify(ciNeeds)) {
  console.error(`needs-status keys ${JSON.stringify(needsStatusKeys)} != ci-status.needs ${JSON.stringify(ciNeeds)}`);
  process.exit(1);
}
for (const [k, expr] of Object.entries(parsed["needs-status"])) {
  const want = `toJSON(needs.${k}.result)`;
  if (expr !== want) { console.error(`needs-status[${k}] = ${expr}, want ${want}`); process.exit(1); }
}
for (const [k, expr] of Object.entries(parsed["scope-outputs"])) {
  const want = `toJSON(needs.select-tests.outputs.${k})`;
  if (expr !== want) { console.error(`scope-outputs[${k}] = ${expr}, want ${want}`); process.exit(1); }
}
for (const [lane, outKey] of Object.entries(parsed["scope-map"])) {
  if (!(lane in parsed["needs-status"])) { console.error(`scope-map lane ${lane} missing from needs-status`); process.exit(1); }
  if (!(outKey in parsed["scope-outputs"])) { console.error(`scope-map output ${outKey} missing from scope-outputs`); process.exit(1); }
}
JS
); then
  ok "options-json format() placeholders resolve cleanly to exact needs.<lane>.result, needs.select-tests.outputs.<key>, and ci-status.needs"
else
  fail "options-json format() binding mismatch: $opt_err"
fi

# shellcheck disable=SC2016 # a workflow literal to match, not a shell expansion
for line in "&& needs.select-tests.outputs.run_check_tests == 'true' }}" \
  "&& needs.select-tests.outputs.run_selection == 'true' }}" \
  "&& needs.select-tests.outputs.run_hook_budget_windows == 'true' }}"; do
  if grep -qF -- "$line" "$WORKFLOW"; then ok "the workflow carries '$line'"; else fail "the workflow lost '$line'"; fi
done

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

shard_step="$(awk '/^  - name: Partition the listed suites$/ { on = 1; next }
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
want_plan='1:[1,"scope-1","scope-1"] 3:[1,"scope-1","scope-1"] 8:[1,"scope-1","scope-1"] 9:[2,"scope-1","scope-2"] 128:[16,"scope-1","scope-16"] 129:[16,"scope-1","scope-16"] 197:[16,"scope-1","scope-16"] 2400:[16,"scope-1","scope-16"] '
if [[ "$shard_plan" == "$want_plan" ]]; then
  ok "select-tests plans one semantic partition per 8 listed suites, at most 16 partitions"
else
  fail "the partition step planned [$shard_plan], want [$want_plan]"
fi
# shellcheck disable=SC2016 # literal GitHub Actions expressions to match
for line in '      TRACE_PARTITIONS: ${{ needs.select-tests.outputs.selection_partitions }}' \
  '        partition: ${{ fromJSON(needs.select-tests.outputs.selection_partitions || '\''["none"]'\'') }}'; do
  if grep -qxF -- "$line" "$WORKFLOW"; then ok "verify-test-scope carries '$line'"; else fail "verify-test-scope lost '$line'"; fi
done
# shellcheck disable=SC2016 # literal GitHub Actions expression to match
if grep -qxF -- '      name: selection-trace-${{ github.run_id }}-${{ github.run_attempt }}-${{ strategy.job-index }}' "$VERIFY_WORKFLOW"; then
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
  ok "verify-test-scope traces its partition with --strict and a --budget, and exits with the trace's own status"
else
  fail "verify-test-scope's trace step lost --strict, --shard, its --budget or its closing exit \"\$rc\": [$trace_step]"
fi

test_harness::report
