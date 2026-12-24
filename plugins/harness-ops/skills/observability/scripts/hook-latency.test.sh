#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/observability/otel/handoff.sh
# test-scope: schemas/candidate-handoff/candidate-handoff.schema.json plugins/harness-ops/skills/observability/scripts/*.jq plugins/harness-ops/skills/observability/scripts/hook-latency-*.awk
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT="$SCRIPT_DIR/hook-latency.sh"

# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

record() {
  printf '{"timeUnixNano":"%s000000000","body":{"stringValue":"claude_code.hook_execution_complete"},"attributes":[{"key":"claude.lane","value":{"stringValue":"windows"}},{"key":"session.id","value":{"stringValue":"%s"}},{"key":"event.name","value":{"stringValue":"hook_execution_complete"}},{"key":"event.sequence","value":{"intValue":"7"}},{"key":"hook_event","value":{"stringValue":"%s"}},{"key":"total_duration_ms","value":{"stringValue":"%s"}}],"traceId":"","spanId":""}' \
    "$((EPOCHSECONDS - $4))" "$1" "$2" "$3"
}
line() {
  local IFS=,
  printf '{"resourceLogs":[{"scopeLogs":[{"logRecords":[%s]}]}]}\n' "$*"
}
store() {
  local d="$TMP/$1" s p recs age="${5:-3600}"
  mkdir -p "$d"
  for ((s = 1; s <= $3; s++)); do
    recs=()
    for ((p = 1; p <= $4; p++)); do recs+=("$(record "sess-$s" Stop "$(($2))" "$((age - p))")"); done
    line "${recs[@]}" >>"$d/cc-logs.json"
  done
  printf '%s' "$d"
}
run() {
  out="$(CC_OTEL_STORE="$1" bash "$SCRIPT" "${@:2}" 2>&1)"
  rc=$?
}
flagged() { grep '^!' <<<"$out"; }
assert_routes() {
  assert_contains "$1 names the telemetry-enable step" "$out" "CLAUDE_CODE_ENABLE_TELEMETRY=1"
  assert_contains "$1 names the setup doc" "$out" "context/operator-setup.md"
  assert_contains "$1 names the audit-performance skill" "$out" "/harness-ops:audit-performance"
  assert_contains "$1 names the stop_hook_summary records" "$out" "stop_hook_summary"
}

out="$(bash "$SCRIPT" --help)"
assert_contains "--help prints usage" "$out" "--min-sessions"
run "$TMP" --budget nope
assert_eq "bad --budget exits 2" 2 "$rc"
assert_not_contains "a usage error names no telemetry route" "$out" "stop_hook_summary"
run "$TMP" --min-sessions 2
assert_eq "--min-sessions below 3 exits 2" 2 "$rc"

if command -v duckdb >/dev/null 2>&1; then
  rising="$(store rising '100 + 40 * p' 6 25)"
  run "$rising"
  assert_eq "rising Stop latency exits 1" 1 "$rc"
  assert_contains "rising Stop row is slope-flagged" "$(flagged)" "Stop"
  assert_contains "the flag names the slope reason" "$(flagged)" "slope"
  assert_not_contains "rising Stop p95 is within the default budget" "$out" "p95>budget"
  assert_contains "budgets are labeled as judgment" "$out" "judgment, derived from lib/references/hook-budget.md"

  run "$rising" --budget Stop=99999
  assert_eq "a loose budget does not hide the slope" 1 "$rc"

  flat="$(store flat '200' 6 25)"
  run "$flat"
  assert_eq "flat Stop latency exits 0" 0 "$rc"
  assert_eq "flat Stop row is not flagged" "" "$(flagged)"

  slow="$(store slow '3000' 1 5)"
  run "$slow"
  assert_eq "Stop p95 over budget exits 1" 1 "$rc"
  assert_contains "p95 reason is named" "$out" "p95>budget"
  mixed="$(store mixed '200' 1 5)"
  rec="$(record sess-1 Stop 250 100)"
  line "${rec/'{"stringValue":"250"}'/'{"intValue":"250"}'}" >>"$mixed/cc-logs.json"
  run "$mixed"
  assert_contains "an intValue total_duration_ms fire is counted" "$out" "Stop                     6"
  strings="$(store strings '200' 1 5)"
  sed -i.bak 's/"intValue"/"stringValue"/g' "$strings/cc-logs.json"
  run "$strings"
  assert_contains "a store with no intValue attribute is read" "$out" "Stop                     5"

  run "$slow" --budget Stop=5000
  assert_eq "a budget above p95 clears the flag" 0 "$rc"
  run "$slow" --budget Bogus=5
  assert_contains "an unknown --budget event warns" "$out" "Bogus is not a known hook event"

  run "$(store few-sessions '100 + 40 * p' 4 25)"
  assert_eq "rising over 4 sessions is below --min-sessions" 0 "$rc"
  run "$(store few-fires '100 + 40 * p' 6 19)"
  assert_eq "19 fires per session is below --min-fires" 0 "$rc"
  run "$(store shallow '200 + p' 6 25)"
  assert_eq "a slope under the 100 ms floor is not flagged" 0 "$rc"

  old="$(store old '200' 1 5 $((2 * 86400)))"
  run "$old" --days 1
  assert_eq "fires before --days are excluded" 2 "$rc"
  assert_contains "the exclusion says why" "$out" "no hook_execution_complete rows"
  assert_routes "no rows in the window"
  run "$old" --since 2000-01-01
  assert_eq "--since before the fires includes them" 0 "$rc"
  assert_contains "a window older than the hot store warns about the cold tier" "$out" "cold tier (clean compacts after CC_OTEL_RETENTION_DAYS)"

  empty="$TMP/empty"
  mkdir -p "$empty"
  : >"$empty/cc-logs.json"
  run "$empty"
  assert_eq "empty store exits 2" 2 "$rc"
else
  skip_case "duckdb not found — skipping fixture-store cases"
fi

run "$TMP/missing"
assert_eq "missing store exits 2" 2 "$rc"
if command -v duckdb >/dev/null 2>&1; then
  assert_contains "missing store says why" "$out" "no logs store at"
else
  skip_case "duckdb not found — the duckdb check exits before the store check"
fi
assert_routes "missing store"

if command -v jq >/dev/null 2>&1; then
  run "$TMP/missing" --transcript "$SCRIPT_DIR/fixtures/hook-timing-transcript.jsonl" --budget Stop=800 --budget PreToolUse=1
  assert_eq "missing store with --transcript reads the transcript" 1 "$rc"
  assert_contains "the fallback names lane unknown and the sampled caveat" "$out" "lane unknown; sampled rows get no budget"
  assert_contains "the fallback flags Stop p95 860 over 800" "$out" "unknown"$'\t'"Stop"$'\t'"3"$'\t'"500"$'\t'"860"$'\t'"800"$'\t'"p95>budget"
  assert_contains "the fallback leaves sampled rows unflagged" "$out" "n/a"$'\t'"sampled"
else
  skip_case "jq not found — skipping the --transcript fallback"
fi

nodb_path=""
IFS=: read -ra path_dirs <<<"$PATH"
for d in "${path_dirs[@]}"; do
  [[ -e "$d/duckdb" || -e "$d/duckdb.exe" ]] || nodb_path+="$d:"
done
out="$(PATH="${nodb_path%:}" CC_OTEL_STORE="$TMP/missing" "$BASH" "$SCRIPT" 2>&1)"
rc=$?
assert_eq "missing duckdb exits 2" 2 "$rc"
assert_contains "missing duckdb says why" "$out" "duckdb not found"
assert_routes "missing duckdb"

# shellcheck source=plugins/harness-ops/skills/observability/scripts/handoff-schema-test-helpers.sh
source "$SCRIPT_DIR/handoff-schema-test-helpers.sh"

REPO_FIX="$TMP/repo-fix"
STUB_BIN="$TMP/stub-bin"
mkdir -p "$REPO_FIX" "$STUB_BIN"
printf '#!/bin/sh\nexit 0\n' >"$STUB_BIN/duckdb"
chmod +x "$STUB_BIN/duckdb"
out="$(PATH="$STUB_BIN:$PATH" CC_OTEL_STORE="$TMP/missing" bash "$SCRIPT" --repo "$REPO_FIX" --json --unattended 2>/dev/null)"
rc=$?
assert_eq "--json --unattended on missing store exits 0" 0 "$rc"
assert_contains "missing store envelope has status gap" "$out" '"status":"gap"'
assert_contains "missing store envelope reports otel-store-absent" "$out" '"code":"otel-store-absent"'
validate_schema "missing store hook-latency envelope" "$out"

out="$(PATH="${nodb_path%:}" CC_OTEL_STORE="$TMP/missing" "$BASH" "$SCRIPT" --repo "$REPO_FIX" --json --unattended 2>/dev/null)"
rc=$?
assert_eq "--json --unattended with missing duckdb exits 0" 0 "$rc"
assert_contains "missing duckdb envelope reports tool-missing" "$out" '"code":"tool-missing"'
validate_schema "missing duckdb hook-latency envelope" "$out"

bash "$SCRIPT" --repo "$TMP/no-such-repo" --json --unattended >/dev/null 2>&1
assert_eq "unreadable --repo exits 2" 2 "$?"

if command -v duckdb >/dev/null 2>&1; then
  out="$(CC_OTEL_STORE="$slow" bash "$SCRIPT" --repo "$REPO_FIX" --json 2>/dev/null)"
  rc=$?
  assert_eq "plain --json on slow store exits 1" 1 "$rc"
  assert_contains "plain --json reports flagged count" "$out" '"flagged":1'
  assert_contains "plain --json includes p95>budget reason" "$out" '"p95>budget"'

  out="$(CC_OTEL_STORE="$slow" bash "$SCRIPT" --repo "$REPO_FIX" --json --unattended 2>/dev/null)"
  rc=$?
  assert_eq "--json --unattended on slow store exits 0" 0 "$rc"
  assert_contains "slow store envelope reports cold-tier-excluded partial status" "$out" '"status":"partial"'
  assert_contains "slow store envelope emits hook-latency candidate" "$out" '"dimension":"hook-latency"'
  validate_schema "slow store hook-latency envelope" "$out"

  REPO_STORE="$TMP/repo-with-store"
  mkdir -p "$REPO_STORE/.claude/observability/otel"
  cp "$flat/cc-logs.json" "$REPO_STORE/.claude/observability/otel/cc-logs.json"
  out="$(env -u CC_OTEL_STORE bash "$SCRIPT" --repo "$REPO_STORE" --json --unattended 2>/dev/null)"
  rc=$?
  assert_eq "--repo discovers store without CC_OTEL_STORE" 0 "$rc"
  assert_contains "--repo discovered store status partial" "$out" '"status":"partial"'
  validate_schema "repo-discovered flat store envelope" "$out"
fi

if command -v duckdb >/dev/null 2>&1; then
  partial="$TMP/partial/observability/scripts"
  mkdir -p "$partial"
  ln -s "$SCRIPT_DIR/../otel" "$TMP/partial/observability/"
  cp "$SCRIPT" "$SCRIPT_DIR/hook-latency-flags.awk" "$partial/"
  out="$(CC_OTEL_STORE="$slow" bash "$partial/hook-latency.sh" 2>&1)"
  assert_eq "a copy without its report program exits 2" 2 "$?"
  assert_contains "the refusal names the missing program" "$out" "/hook-latency-table.awk; reinstall the harness-ops plugin"
  out="$(CC_OTEL_STORE="$slow" bash "$partial/hook-latency.sh" --repo "$REPO_FIX" --json --unattended 2>/dev/null)"
  assert_eq "an unattended copy without its row program exits 0" 0 "$?"
  assert_contains "the envelope is a gap, not a clean result" "$out" '"status":"gap"'
  assert_contains "the gap names the missing program" "$out" "/hook-latency-rows.awk"
  validate_schema "missing program hook-latency envelope" "$out"
fi

printf '\n%d case(s), %d failed\n' "$CASE_NUM" "$FAILED"
((FAILED == 0))
