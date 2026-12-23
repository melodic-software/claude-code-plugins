#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT="$SCRIPT_DIR/skill-events.sh"
TRANSCRIPT_CAPTURE="$SCRIPT_DIR/../tests/fixtures/transcript.capture.jsonl"
OTEL_CAPTURE="$SCRIPT_DIR/../../observability/otel/fixtures/cc-logs.capture.json"

# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

CFG="$TMP/config"
SESSION="$CFG/projects/-proj/00000000-0000-4000-8000-000000000001"
mkdir -p "$SESSION/subagents"
cp "$TRANSCRIPT_CAPTURE" "$SESSION.jsonl"
printf '%s\n' '{"type":"assistant","timestamp":"2026-12-01T17:40:00.000Z","sessionId":"00000000-0000-4000-8000-000000000001","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"echo \"name\":\"Skill\""}}]}}' 'not json "name":"Skill"' >>"$SESSION.jsonl"
sed -e 's/"isSidechain":false/"isSidechain":true/' -e 's/source-control:pull-request/implementation:report/' "$TRANSCRIPT_CAPTURE" | head -n 1 >"$SESSION/subagents/agent-1.jsonl"
sed 's/"skill":"source-control:pull-request"/"skill":"\/tdd:principles"/' "$TRANSCRIPT_CAPTURE" | head -n 1 >"$CFG/projects/-proj/slash.jsonl"
sed -e 's/<command-name>\/session-flow:keep-going/<command-name>implementation:report/' "$TRANSCRIPT_CAPTURE" | tail -n 1 >"$CFG/projects/-proj/preload.jsonl"
sed 's/source-control:pull-request/stale:skill/' "$TRANSCRIPT_CAPTURE" | head -n 1 >"$CFG/projects/-proj/old.jsonl"
touch -t 202501010000 "$CFG/projects/-proj/old.jsonl"

out="$(bash "$SCRIPT" --source transcript --config-dir "$CFG" 2>"$TMP/err")"
rc=$?
assert_exit "transcript source exits 0" 0 "$rc"
assert_contains "reads a captured Skill tool call, keeping the transcript's milliseconds" "$out" '{"ts":"2026-12-01T17:38:15.689Z","skill":"source-control:pull-request","session_id":"00000000-0000-4000-8000-000000000001","invocation_trigger":null,"source":"transcript"}'
assert_contains "reads a captured typed slash command as user-slash" "$out" '{"ts":"2026-12-01T17:25:48.263Z","skill":"session-flow:keep-going","session_id":"00000000-0000-4000-8000-000000000001","invocation_trigger":"user-slash","source":"transcript"}'
assert_contains "reads a subagent transcript" "$out" '"skill":"implementation:report"'
assert_contains "drops a leading slash from a Skill tool call's skill" "$out" '"skill":"tdd:principles"'
assert_eq "emits only the four invocations: a command name with no slash is a loaded skill, not a typed command" 4 "$(grep -c . <<<"$out")"
assert_not_contains "never copies the Skill tool's args" "$out" "args the user wrote"
assert_not_contains "skips a file older than --days" "$out" "stale:skill"
assert_contains "names the source on stderr" "$(cat "$TMP/err")" "read transcripts modified in the last 90 days"

out="$(CC_OTEL_STORE="$TMP/no-store" bash "$SCRIPT" --config-dir "$CFG" 2>"$TMP/err")"
assert_contains "auto falls back to transcripts with no OTEL store" "$out" '"skill":"source-control:pull-request"'
assert_contains "…and says so" "$(cat "$TMP/err")" "read transcripts"

out="$(CC_OTEL_STORE="$TMP/no-store" bash "$SCRIPT" --source otel 2>&1)"
assert_exit "otel source with no store exits 2" 2 "$?"
assert_contains "…and names the transcript route" "$out" "--source transcript"

QUIET="$TMP/quiet"
mkdir -p "$QUIET/projects/-proj"
sed -n 2p "$TRANSCRIPT_CAPTURE" | sed 's/<command-name>[^<]*<\/command-name>//' >"$QUIET/projects/-proj/s.jsonl"
out="$(bash "$SCRIPT" --source transcript --config-dir "$QUIET" 2>"$TMP/err")"
assert_exit "transcripts with no skill invocation still exit 0" 0 "$?"
assert_eq "…print nothing" "" "$out"
assert_contains "…and name the source" "$(cat "$TMP/err")" "read transcripts"

bash "$SCRIPT" --source transcript --config-dir "$TMP/none" >/dev/null 2>&1
assert_exit "no projects directory exits 2" 2 "$?"
bash "$SCRIPT" --days 0 >/dev/null 2>&1
assert_exit "--days 0 exits 2" 2 "$?"

if command -v duckdb >/dev/null 2>&1; then
  STORE="$TMP/store"
  mkdir -p "$STORE/cold"
  cp "$OTEL_CAPTURE" "$STORE/cc-logs.json"
  out="$(CC_OTEL_STORE="$STORE" bash "$SCRIPT" --config-dir "$CFG" 2>"$TMP/err")"
  assert_contains "auto reads a captured skill_activated event, with milliseconds" "$out" '{"ts":"2026-12-01T13:59:46.700Z","skill":"source-control:worktree","session_id":"00000000-0000-4000-8000-000000000001","invocation_trigger":"nested-skill","source":"otel"}'
  assert_eq "…every captured activation and nothing else" 3 "$(grep -c . <<<"$out")"
  assert_not_contains "…and reads no transcript when OTEL has rows" "$out" '"source":"transcript"'
  assert_contains "…and says so" "$(cat "$TMP/err")" "read the OTEL store"

  PLACEHOLDER="$TMP/placeholder"
  mkdir -p "$PLACEHOLDER"
  jq -c '.resourceLogs[0].scopeLogs[0].logRecords |= map(.attributes |= map(if .key == "skill.name" then .value.stringValue = "custom_skill" else . end))' \
    "$OTEL_CAPTURE" >"$PLACEHOLDER/cc-logs.json"
  out="$(CC_OTEL_STORE="$PLACEHOLDER" bash "$SCRIPT" --config-dir "$CFG" 2>"$TMP/err")"
  assert_contains "auto falls back to transcripts when every OTEL skill name is the custom_skill placeholder" "$out" '"source":"transcript"'
  assert_not_contains "…and prints no placeholder row" "$out" "custom_skill"
  out="$(CC_OTEL_STORE="$PLACEHOLDER" bash "$SCRIPT" --source otel 2>/dev/null)"
  assert_eq "--source otel still prints the placeholder rows" 3 "$(grep -c '"skill":"custom_skill"' <<<"$out")"

  jq -c '.resourceLogs[0].scopeLogs[0].logRecords |= map(select(.attributes | any(.key == "event.name" and .value.stringValue == "skill_activated"))
    | .timeUnixNano = "1793520000000000000"
    | .attributes |= map(if .key == "skill.name" then .value.stringValue = "tdd:principles" else . end))' \
    "$OTEL_CAPTURE" >"$TMP/cold.json"
  CC_OTEL_STORE="$TMP/no-store" duckdb -init "$SCRIPT_DIR/../../observability/otel/cc-otel.sql" \
    -c "COPY (SELECT * EXCLUDE (attributes_list), to_json(attributes_list) AS log_attributes_raw FROM cc_logs_from('$TMP/cold.json')) TO '$STORE/cold/cc-logs-20261101T000000Z.parquet' (FORMAT PARQUET);" >/dev/null 2>&1
  out="$(CC_OTEL_STORE="$STORE" bash "$SCRIPT" --source otel 2>/dev/null)"
  assert_contains "the cold tier's events are read with the hot ones" "$out" '"ts":"2026-11-01T08:00:00.000Z","skill":"tdd:principles"'
  assert_eq "…hot and cold together" 6 "$(grep -c . <<<"$out")"
else
  skip_case "duckdb not found: OTEL cases"
fi

printf '\n%d case(s), %d failed\n' "$CASE_NUM" "$FAILED"
((FAILED == 0))
