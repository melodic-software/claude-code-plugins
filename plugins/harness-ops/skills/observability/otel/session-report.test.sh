#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CAPTURE="$SCRIPT_DIR/fixtures/cc-logs.capture.json"
SID=00000000-0000-4000-8000-000000000001

# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

if ! command -v duckdb >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: duckdb or jq not found"
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
if command -v cygpath >/dev/null 2>&1; then
  TMP="$(cygpath -m "$TMP")"
  SCRIPT_DIR="$(cygpath -m "$SCRIPT_DIR")"
fi

cp "$CAPTURE" "$TMP/cc-logs.json"
jq -c '.resourceLogs[0].scopeLogs[0].logRecords |= map(select(.attributes | any(.key == "decision" and .value.stringValue == "reject")))
  | .resourceLogs[0].scopeLogs[0].logRecords |= map(.attributes |= map(if .key == "session.id" then .value.stringValue = "00000000-0000-4000-8000-000000000002" elif .key == "tool_name" then .value.stringValue = "OtherSessionTool" else . end))' \
  "$CAPTURE" >>"$TMP/cc-logs.json"

out="$(CC_OTEL_STORE="$TMP/no-store" duckdb -list -noheader -separator $'\t' \
  -init "$SCRIPT_DIR/cc-otel.sql" \
  -cmd "SET VARIABLE src = '$TMP/cc-logs.json'; SET VARIABLE sid = '$SID';" \
  -f "$SCRIPT_DIR/session-report.sql" 2>/dev/null | tr -d '\r')"

assert_contains "events: tool_decision count from the capture" "$out" $'events\ttool_decision\t6'
assert_contains "events: skill_activated count from the capture" "$out" $'events\tskill_activated\t3'
assert_contains "hooks: PreToolUse total_duration_ms, a string in the capture" "$out" $'hooks\tPreToolUse\t1\t98.0\t98.0\t98.0'
assert_contains "hooks: SessionStart is its own row" "$out" $'hooks\tSessionStart\t1\t194.0\t194.0\t194.0'
assert_contains "refused: a config reject" "$out" $'refused\t2026-12-01 14:02:51.731\tBash\tconfig'
assert_contains "refused: a hook reject" "$out" $'refused\t2026-12-01 14:04:08.087\tMonitor\thook'
assert_eq "refused: accepts are not refusals" 3 "$(grep -c $'^refused\t' <<<"$out")"
assert_contains "failed: a failed tool call with its error type" "$out" $'failed\t2026-12-01 13:59:07.636\tBash\tShellError'
assert_eq "failed: successful results are left out" 3 "$(grep -c $'^failed\t' <<<"$out")"
assert_contains "skills: the activation with its trigger" "$out" $'skills\t2026-12-01 13:59:46.7\tsource-control:worktree\tnested-skill'
assert_contains "api_errors: the status code, an int in the capture" "$out" $'api_errors\t2026-12-01 15:45:03.555\tclaude-opus-5-5\t429'
assert_not_contains "another session's rows stay out" "$out" "OtherSessionTool"

printf '\n%d case(s), %d failed\n' "$CASE_NUM" "$FAILED"
((FAILED == 0))
