#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=../../../lib/test-helpers.sh
source "$SCRIPT_DIR/../../../lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

if ! command -v duckdb >/dev/null 2>&1; then
  echo "SKIP: duckdb not found"
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

attr() { printf '{"key":"%s","value":{"stringValue":"%s"}}' "$1" "$2"; }
rec() {
  local t="$1" sid="$2" event="$3" seq="$4"
  shift 4
  local extra=""
  while (($#)); do
    extra+=",$(attr "$1" "$2")"
    shift 2
  done
  printf '{"timeUnixNano":"%s000000000","body":{"stringValue":"claude_code.%s"},"attributes":[%s,%s,{"key":"event.sequence","value":{"intValue":"%s"}}%s],"traceId":"","spanId":""}' \
    "$t" "$event" "$(attr session.id "$sid")" "$(attr event.name "$event")" "$seq" "$extra"
}
records=(
  "$(rec 1793520000 s1 hook_execution_complete 1 hook_event PreToolUse total_duration_ms 100)"
  "$(rec 1793520001 s1 hook_execution_complete 2 hook_event PreToolUse total_duration_ms 300)"
  "$(rec 1793520002 s1 hook_execution_complete 3 hook_event Stop total_duration_ms 50)"
  "$(rec 1793520003 s1 tool_decision 4 tool_name Bash decision reject source hook)"
  "$(rec 1793520004 s1 tool_decision 5 tool_name Read decision accept source config)"
  "$(rec 1793520005 s1 tool_result 6 tool_name Bash success false error_type ShellError)"
  "$(rec 1793520006 s1 skill_activated 7 skill.name tdd:principles invocation_trigger claude-proactive)"
  "$(rec 1793520007 s2 tool_decision 1 tool_name Write decision reject source config)"
)
(
  IFS=,
  printf '{"resourceLogs":[{"scopeLogs":[{"logRecords":[%s]}]}]}\n' "${records[*]}"
) >"$TMP/cc-logs.json"

out="$(CC_OTEL_STORE="$TMP/no-store" duckdb -list -noheader -separator $'\t' \
  -init "$SCRIPT_DIR/cc-otel.sql" \
  -cmd "SET VARIABLE src = '$TMP/cc-logs.json'; SET VARIABLE sid = 's1';" \
  -f "$SCRIPT_DIR/session-report.sql" 2>/dev/null | tr -d '\r')"

assert_contains "hooks: PreToolUse firings, p50, max and total" "$out" $'hooks\tPreToolUse\t2\t200.0\t300.0\t400.0'
assert_contains "hooks: Stop is its own row" "$out" $'hooks\tStop\t1\t50.0\t50.0\t50.0'
assert_contains "refused: the reject with its source" "$out" $'refused\t2026-11-01 08:00:03\tBash\thook'
assert_not_contains "refused: an accept is not a refusal" "$out" $'refused\t2026-11-01 08:00:04'
assert_contains "failed: the failed tool call with its error type" "$out" $'failed\t2026-11-01 08:00:05\tBash\tShellError'
assert_contains "skills: the activation with its trigger" "$out" $'skills\t2026-11-01 08:00:06\ttdd:principles\tclaude-proactive'
assert_not_contains "another session's rows stay out" "$out" "Write"
assert_contains "events: counts per event name" "$out" $'events\thook_execution_complete\t3'

printf '\n%d case(s), %d failed\n' "$CASE_NUM" "$FAILED"
((FAILED == 0))
