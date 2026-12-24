#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/observability/otel/usage-tables.sql plugins/harness-ops/skills/observability/otel/cc-otel.sql
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT="$SCRIPT_DIR/usage-tables.sh"
# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

point() {
  local attrs="{\"key\":\"session.id\",\"value\":{\"stringValue\":\"$2\"}},{\"key\":\"model\",\"value\":{\"stringValue\":\"$3\"}}"
  [[ "$4" == - ]] || attrs+=",{\"key\":\"effort\",\"value\":{\"stringValue\":\"$4\"}}"
  [[ "$5" == - ]] || attrs+=",{\"key\":\"type\",\"value\":{\"stringValue\":\"$5\"}}"
  printf '{"timeUnixNano":"%s000000000","attributes":[%s],"asDouble":%s}' "$1" "$attrs" "$6"
}
metric() {
  local name="$1" temporality=1 IFS=,
  shift
  [[ "$1" == "{"* ]] || { temporality="$1" && shift; }
  printf '{"resourceMetrics":[{"scopeMetrics":[{"metrics":[{"name":"%s","unit":"x","sum":{"dataPoints":[%s],"aggregationTemporality":%s,"isMonotonic":true}}]}]}]}\n' "$name" "$*" "$temporality"
}
run() {
  out="$(CC_OTEL_STORE="$1" bash "$SCRIPT" "${@:2}" 2>&1)"
  rc=$?
}

run "$TMP" --since "2026-01-01'; DROP"
assert_eq "a date holding a quote exits 2" 2 "$rc"
run "$TMP"
assert_eq "no scope exits 2" 2 "$rc"
run "$TMP/none" --since 2026-01-01
assert_eq "no store exits 2" 2 "$rc"

if command -v duckdb >/dev/null 2>&1; then
  day=86400 now=1780000000
  {
    metric claude_code.token.usage \
      "$(point $((now - 9 * day)) s-old m-a high input 5000)" \
      "$(point "$now" s-new m-a high input 1000)" "$(point "$now" s-new m-a high output 200)" \
      "$(point "$now" s-new m-a high cacheRead 9000)" "$(point "$now" s-new m-a high cacheCreation 1000)" \
      "$(point "$now" s-new m-b - input 7)"
    metric claude_code.cost.usage "$(point "$now" s-new m-a high - 1.25)"
  } >"$TMP/cc-metrics.json"
  start=2026-05-27 oldest=2026-05-19 early=2026-03-29

  run "$TMP" --since "$start"
  assert_eq "a scope the store covers renders" 0 "$rc"
  assert_contains "tokens and cost come by model and effort, older rows left out" "$out" "| m-a | high | 1.0K | 200 | \$1.25 |"
  assert_contains "a request with no effort is kept as unset" "$out" "| m-b | unset | 7 | 0 | \$0.00 |"
  assert_contains "cache health is a ratio" "$out" "| m-a | high | 9.0K | 1.0K | 9.0:1 |"
  run "$TMP" --session s-old
  assert_contains "a session scope reads that session only" "$out" "| **Total** | | **5.0K** | **0** | **\$0.00** |"
  run "$TMP" --since "$early"
  assert_eq "a scope older than the store exits 3, not a short total" 3 "$rc"
  run "$TMP" --since "${oldest}T00:00:00Z"
  assert_eq "a time earlier on the day the store starts exits 3" 3 "$rc"
  run "$TMP" --since "$oldest"
  assert_eq "a bare date on the day the store starts renders" 0 "$rc"
  run "$TMP" --since 1970-01-01T00:00:00Z
  assert_contains "the all scope renders what the store holds and says where it starts" "$rc $out" "Source: OTEL store, hot tier, from ${oldest}T"
  run "$TMP" --session s-none
  assert_eq "an empty scope exits 3" 3 "$rc"

  mkdir -p "$TMP/cold"
  duckdb -c "COPY (SELECT TIMESTAMP '$early 12:00:00' AS event_time, 's-cold' AS session_id, 'claude_code.token.usage' AS metric_name, 'm-c' AS model, 'low' AS effort, 'input' AS attr_type, 3000.0 AS value) TO '$TMP/cold/cc-metrics-20260101T000000Z.parquet' (FORMAT parquet)" >/dev/null
  run "$TMP" --since "$early"
  assert_eq "the cold tier extends the range the store covers" 0 "$rc"
  assert_contains "cold rows are counted" "$out" "| m-c | low | 3.0K | 0 | \$0.00 |"

  mkdir -p "$TMP/aged"
  cp -R "$TMP/cold" "$TMP/aged/"
  run "$TMP/aged" --since "$early"
  assert_contains "a store with no hot file reads the cold tier" "$rc $out" "| m-c | low | 3.0K | 0 | \$0.00 |"
  : >"$TMP/aged/cc-metrics.json"
  run "$TMP/aged" --since "$early"
  assert_eq "a hot file emptied by the prune still renders" 0 "$rc"
  assert_contains "the cold rows are read past an empty hot file" "$out" "| m-c | low | 3.0K | 0 | \$0.00 |"
  assert_contains "the source line names the tier that was read" "$out" "OTEL store, cold tier"
  rm -r "$TMP/aged/cold"
  run "$TMP/aged" --since "$early"
  assert_eq "an empty hot file with no cold tier exits 3" 3 "$rc"

  mkdir -p "$TMP/cumulative/cold"
  metric claude_code.token.usage 2 "$(point "$now" s-cum m-a high input 1000)" >"$TMP/cumulative/cc-metrics.json"
  metric claude_code.token.usage "$(point $((now + day)) s-delta m-a high input 10)" >>"$TMP/cumulative/cc-metrics.json"
  run "$TMP/cumulative" --session s-cum
  assert_eq "cumulative metrics exit 2, not an inflated total" 2 "$rc"
  assert_contains "the refusal names the setting to change" "$out" "OTEL_EXPORTER_OTLP_METRICS_TEMPORALITY_PREFERENCE=delta"
  run "$TMP/cumulative" --session s-delta
  assert_eq "a delta session in the same store renders" 0 "$rc"
  CC_OTEL_STORE="$TMP/cumulative" duckdb -init "$SCRIPT_DIR/../otel/cc-otel.sql" -c "COPY (SELECT * FROM cc_metrics) TO '$TMP/cumulative/cold/cc-metrics-20260601T000000Z.parquet' (FORMAT parquet)" >/dev/null 2>&1
  : >"$TMP/cumulative/cc-metrics.json"
  run "$TMP/cumulative" --session s-cum
  assert_eq "cumulative metrics that aged to the cold tier exit 2" 2 "$rc"
else
  echo "skip: duckdb not found, fixture-store cases not run"
fi
printf '\n%d case(s), %d failed\n' "$CASE_NUM" "$FAILED"
((FAILED == 0))
