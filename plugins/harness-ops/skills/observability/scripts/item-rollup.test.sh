#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/observability/otel/handoff.sh
# test-scope: docs/contracts/candidate-handoff/candidate-handoff.schema.json
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT="$SCRIPT_DIR/item-rollup.sh"

# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s: expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

readonly ITEM_A=https://github.com/o/r/issues/1
readonly ITEM_B=https://github.com/o/r/issues/2

attrs() {
  local out="{\"key\":\"session.id\",\"value\":{\"stringValue\":\"$1\"}}"
  [[ "$2" == - ]] || out+=",{\"key\":\"autonomy.work_item.url\",\"value\":{\"stringValue\":\"$2\"}}"
  [[ "$3" == - ]] || out+=",{\"key\":\"ccr.session.id\",\"value\":{\"stringValue\":\"$3\"}}"
  printf '%s' "$out"
}
point() {
  local a
  a="$(attrs "$1" "$2" "$3")"
  [[ "$4" == - ]] || a+=",{\"key\":\"type\",\"value\":{\"stringValue\":\"$4\"}}"
  printf '{"timeUnixNano":"%s000000000","attributes":[%s],%s}' "$EPOCHSECONDS" "$a" "$5"
}
metric() {
  local name="$1" temporality="$2" IFS=,
  shift 2
  printf '{"resourceMetrics":[{"scopeMetrics":[{"metrics":[{"name":"%s","unit":"x","sum":{"dataPoints":[%s],"aggregationTemporality":%s,"isMonotonic":true}}]}]}]}\n' \
    "$name" "$*" "$temporality"
}
event() {
  printf '{"resourceLogs":[{"scopeLogs":[{"logRecords":[{"timeUnixNano":"%s000000000","body":{"stringValue":"claude_code.%s"},"attributes":[%s,{"key":"event.name","value":{"stringValue":"%s"}},{"key":"event.sequence","value":{"intValue":"1"}}%s],"traceId":"","spanId":""}]}]}]}\n' \
    "$EPOCHSECONDS" "$4" "$(attrs "$1" "$2" "$3")" "$4" "${5:+,$5}"
}
TOKENS=claude_code.token.usage
COST=claude_code.cost.usage

run() {
  out="$(CC_OTEL_STORE="$1" bash "$SCRIPT" "${@:2}" 2>&1)"
  rc=$?
  flat="$(tr -s ' ' <<<"$out")"
}

out="$(bash "$SCRIPT" --help)"
assert_contains "--help prints usage" "$out" "--session-map"
run "$TMP" --bogus
assert_eq "an unknown argument exits 2" 2 "$rc"
run "$TMP" --session-map "$TMP/absent.tsv"
assert_eq "a missing session map exits 2" 2 "$rc"
printf "cse_1\t%s'); DROP TABLE x; --\n" "$ITEM_B" >"$TMP/quote.tsv"
run "$TMP" --session-map "$TMP/quote.tsv"
assert_eq "a map line with a quote exits 2" 2 "$rc"
assert_contains "the bad map line is named" "$out" "session map line 1"
printf 'cse_1\t%s/\n' "$ITEM_B" >"$TMP/slash.tsv"
run "$TMP" --session-map "$TMP/slash.tsv"
assert_eq "a map URL with a trailing slash exits 2" 2 "$rc"
assert_contains "the trailing-slash line is named" "$out" "session map line 1"
printf "cse_1'); DROP TABLE x; --\t%s\n" "$ITEM_B" >"$TMP/ccr-quote.tsv"
run "$TMP" --session-map "$TMP/ccr-quote.tsv"
assert_eq "a map session id with a quote exits 2" 2 "$rc"
assert_contains "the bad session id line is named" "$out" "session map line 1"
run "$TMP/missing"
assert_eq "a missing store exits 2" 2 "$rc"
assert_contains "the missing store names the metrics file" "$out" "cc-metrics.json"

if command -v duckdb >/dev/null 2>&1; then
  main="$TMP/main"
  mkdir -p "$main"
  {
    metric "$TOKENS" 1 \
      "$(point s-1 "$ITEM_A" - input '"asInt":"100"')" \
      "$(point s-1 "$ITEM_A" - output '"asDouble":20')" \
      "$(point s-1 "$ITEM_A" - cacheRead '"asInt":"1000"')" \
      "$(point s-1 "$ITEM_A" - cacheCreation '"asInt":"50"')"
    metric "$TOKENS" 1 \
      "$(point s-2 "$ITEM_B" - input '"asInt":"10"')" \
      "$(point s-2 "$ITEM_B" - output '"asInt":"5"')"
    metric "$TOKENS" 1 \
      "$(point s-3 - cse_1 input '"asInt":"7"')" \
      "$(point s-3 - cse_1 output '"asInt":"3"')" \
      "$(point s-3 - cse_1 cacheCreation '"asInt":"30"')"
    metric "$COST" 1 "$(point s-1 "$ITEM_A" - - '"asDouble":1.2345')"
  } >"$main/cc-metrics.json"
  {
    event s-1 "$ITEM_A" - user_prompt
    event s-1 "$ITEM_A" - user_prompt
    event s-1 "$ITEM_A" - user_prompt '{"key":"delivery.mode","value":{"stringValue":"mid_turn"}}'
    event s-1 "$ITEM_A" - api_request '{"key":"cost_usd","value":{"doubleValue":6.789}}'
    event s-2 "$ITEM_B" - user_prompt
    event s-3 - cse_1 user_prompt
    event s-3 - cse_1 user_prompt
  } >"$main/cc-logs.json"
  before="$(cat "$main"/* | cksum)"

  run "$main"
  assert_eq "a rollup exits 0" 0 "$rc"
  assert_contains "columns" "$flat" "item sessions cloud turns input output cacheRead cacheCreation tokens"
  assert_contains "item A totals, its mid-turn message not a turn" "$flat" "$ITEM_A 1 0 2 100 20 1000 50 1170"
  assert_contains "item B totals, local only" "$flat" "$ITEM_B 1 0 1 10 5 0 0 15"
  assert_contains "an unmapped cloud session is unattributed" "$flat" "(no item) 1 1 2 7 3 0 30 40"
  assert_not_contains "no cost metric value" "$out" "1.2345"
  assert_not_contains "no api_request cost" "$out" "6.789"
  assert_not_contains "no dollar sign" "${out//$main/}" '$'
  assert_not_contains "no usd" "${out//$main/}" "usd"

  printf '# dispatcher record\n\ncse_1\t%s\n' "$ITEM_B" >"$TMP/map.tsv"
  run "$main" --session-map "$TMP/map.tsv"
  assert_eq "a mapped rollup exits 0" 0 "$rc"
  assert_contains "the map joins the cloud session to item B" "$flat" "$ITEM_B 2 1 3 17 8 0 30 55"
  assert_contains "item A is unchanged" "$flat" "$ITEM_A 1 0 2 100 20 1000 50 1170"
  assert_not_contains "nothing is left unattributed" "$out" "(no item)"
  assert_contains "the cloud session row" "$flat" "$ITEM_B cse_1 2 7 3 0 30"
  assert_eq "the store is not modified" "$before" "$(cat "$main"/* | cksum)"

  instore="$TMP/instore"
  mkdir -p "$instore"
  cp "$main/cc-metrics.json" "$instore/"
  {
    event s-1 "$ITEM_A" - user_prompt
    event s-1 "$ITEM_A" - user_prompt
    event s-2 "$ITEM_B" - user_prompt
    event s-3 "$ITEM_B" cse_1 user_prompt
    event s-3 "$ITEM_B" cse_1 user_prompt
  } >"$instore/cc-logs.json"
  run "$instore"
  assert_eq "an in-store mapped rollup exits 0" 0 "$rc"
  assert_contains "pairs in the store join the cloud session to item B" "$flat" "$ITEM_B 2 1 3 17 8 0 30 55"

  printf 'cse_1\t%s\n' "$ITEM_A" >"$TMP/conflict.tsv"
  run "$instore" --session-map "$TMP/conflict.tsv"
  assert_eq "a conflicting map still renders" 0 "$rc"
  assert_contains "a cloud session tied to two items is named" "$out" "tied to more than one item: cse_1"
  assert_contains "its item-less tokens stay unattributed" "$flat" "(no item) 1 1 0 7 3 0 30 40"
  assert_contains "its own-item turns stay with item B" "$flat" "$ITEM_B 2 1 3 10 5 0 0 15"

  cumulative="$TMP/cumulative"
  mkdir -p "$cumulative"
  cp "$main/cc-logs.json" "$cumulative/"
  metric "$TOKENS" 2 "$(point s-1 "$ITEM_A" - input '"asInt":"100"')" >"$cumulative/cc-metrics.json"
  run "$cumulative"
  assert_eq "a non-delta token metric exits 2" 2 "$rc"
  assert_contains "the non-delta store says why" "$out" "cannot sum cumulative metrics"

  empty="$TMP/empty"
  mkdir -p "$empty"
  : >"$empty/cc-metrics.json"
  : >"$empty/cc-logs.json"
  run "$empty"
  assert_eq "an empty store exits 2" 2 "$rc"
else
  skip_case "duckdb not found: skipping fixture-store cases"
fi

REPO_ROOT="${SCRIPT_DIR%/*/*/*/*/*}"
SCHEMA="$REPO_ROOT/docs/contracts/candidate-handoff/candidate-handoff.schema.json"
validate_schema() {
  local label="$1" payload="$2"
  if ! command -v check-jsonschema >/dev/null 2>&1 || [[ ! -f "$SCHEMA" ]]; then
    return 0
  fi
  local tf="$TMP/schema-check.json"
  printf '%s\n' "$payload" >"$tf"
  if check-jsonschema --schemafile "$SCHEMA" "$tf" >/dev/null 2>&1; then
    pass "$label (candidate-handoff/v1 schema valid)"
  else
    fail "$label (candidate-handoff/v1 schema valid)" "schema valid" "$(check-jsonschema --schemafile "$SCHEMA" "$tf" 2>&1)"
  fi
}

REPO_FIX="$TMP/repo-fix"
mkdir -p "$REPO_FIX"
out="$(CC_OTEL_STORE="$TMP/missing" bash "$SCRIPT" --repo "$REPO_FIX" --json --unattended 2>/dev/null)"
rc=$?
assert_eq "--json --unattended on missing store exits 0" 0 "$rc"
assert_contains "missing store envelope has status gap" "$out" '"status":"gap"'
assert_contains "missing store envelope reports otel-store-absent" "$out" '"code":"otel-store-absent"'
validate_schema "missing store item-rollup envelope" "$out"

bash "$SCRIPT" --repo "$TMP/missing-repo" --json --unattended >/dev/null 2>&1
assert_eq "unreadable --repo exits 2" 2 "$?"

if command -v duckdb >/dev/null 2>&1; then
  out="$(CC_OTEL_STORE="$main" bash "$SCRIPT" --repo "$REPO_FIX" --json 2>/dev/null)"
  rc=$?
  assert_eq "plain --json rollup exits 0" 0 "$rc"
  assert_contains "plain --json contains item A tokens" "$out" '"tokens":1170'
  assert_not_contains "plain --json emits no dollar sign" "${out//$main/}" '$'
  assert_not_contains "plain --json emits no usd" "${out//$main/}" "usd"

  out="$(CC_OTEL_STORE="$main" bash "$SCRIPT" --repo "$REPO_FIX" --json --unattended 2>/dev/null)"
  rc=$?
  assert_eq "--json --unattended rollup exits 0" 0 "$rc"
  assert_contains "unattended rollup envelope has status ok" "$out" '"status":"ok"'
  assert_contains "unattended rollup emits unattributed-item-usage candidate" "$out" '"dimension":"unattributed-item-usage"'
  validate_schema "unattributed item-rollup envelope" "$out"

  out="$(CC_OTEL_STORE="$cumulative" bash "$SCRIPT" --repo "$REPO_FIX" --json --unattended 2>/dev/null)"
  rc=$?
  assert_eq "--json --unattended cumulative store exits 0" 0 "$rc"
  assert_contains "cumulative store envelope reports non-delta-temporality" "$out" '"code":"non-delta-temporality"'
  validate_schema "cumulative item-rollup envelope" "$out"
fi

printf '\n%d case(s), %d failed\n' "$CASE_NUM" "$FAILED"
((FAILED == 0))
