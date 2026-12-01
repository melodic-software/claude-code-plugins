#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT="$SCRIPT_DIR/skill-events.sh"

# shellcheck source=../../../lib/test-helpers.sh
source "$SCRIPT_DIR/../../../lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

CFG="$TMP/config"
mkdir -p "$CFG/projects/-proj/sess-a/subagents"
cat >"$CFG/projects/-proj/sess-a.jsonl" <<'EOF'
{"type":"assistant","timestamp":"2026-11-01T10:00:00.123Z","sessionId":"sess-a","message":{"content":[{"type":"text","text":"x"},{"type":"tool_use","name":"Skill","input":{"skill":"tdd:principles","args":"private args"}}]}}
{"type":"user","timestamp":"2026-11-01T09:00:00.000Z","sessionId":"sess-a","message":{"content":"<command-message>implementation:implement</command-message>\n<command-name>/implementation:implement</command-name>"}}
{"type":"assistant","timestamp":"2026-11-01T11:00:00.000Z","sessionId":"sess-a","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"echo \"name\":\"Skill\""}}]}}
not json "name":"Skill"
EOF
cat >"$CFG/projects/-proj/sess-a/subagents/agent-1.jsonl" <<'EOF'
{"type":"assistant","timestamp":"2026-11-01T12:00:00Z","sessionId":"sess-a","isSidechain":true,"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"implementation:report"}}]}}
EOF
printf '%s\n' '{"type":"assistant","timestamp":"2025-01-01T00:00:00Z","sessionId":"old","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"stale:skill"}}]}}' >"$CFG/projects/-proj/old.jsonl"
touch -t 202501010000 "$CFG/projects/-proj/old.jsonl"

out="$(bash "$SCRIPT" --source transcript --config-dir "$CFG" 2>"$TMP/err")"
rc=$?
assert_exit "transcript source exits 0" 0 "$rc"
assert_contains "reads a Skill tool call, dropping fractional seconds" "$out" '{"ts":"2026-11-01T10:00:00Z","skill":"tdd:principles","session_id":"sess-a","invocation_trigger":null,"source":"transcript"}'
assert_contains "reads a typed slash command as user-slash" "$out" '{"ts":"2026-11-01T09:00:00Z","skill":"implementation:implement","session_id":"sess-a","invocation_trigger":"user-slash","source":"transcript"}'
assert_contains "reads a subagent transcript" "$out" '"skill":"implementation:report"'
assert_eq "emits only the three invocations" 3 "$(grep -c . <<<"$out")"
assert_not_contains "never copies the Skill tool's args" "$out" "private args"
assert_not_contains "skips a file older than --days" "$out" "stale:skill"
assert_contains "names the source on stderr" "$(cat "$TMP/err")" "read transcripts modified in the last 90 days"

out="$(CC_OTEL_STORE="$TMP/no-store" bash "$SCRIPT" --config-dir "$CFG" 2>"$TMP/err")"
assert_contains "auto falls back to transcripts with no OTEL store" "$out" '"skill":"tdd:principles"'
assert_contains "…and says so" "$(cat "$TMP/err")" "read transcripts"

out="$(CC_OTEL_STORE="$TMP/no-store" bash "$SCRIPT" --source otel 2>&1)"
assert_exit "otel source with no store exits 2" 2 "$?"
assert_contains "…and names the transcript route" "$out" "--source transcript"

bash "$SCRIPT" --source transcript --config-dir "$TMP/none" >/dev/null 2>&1
assert_exit "no projects directory exits 2" 2 "$?"
bash "$SCRIPT" --days 0 >/dev/null 2>&1
assert_exit "--days 0 exits 2" 2 "$?"

if command -v duckdb >/dev/null 2>&1; then
  STORE="$TMP/store"
  mkdir -p "$STORE"
  rec() {
    printf '{"timeUnixNano":"%s000000000","body":{"stringValue":"claude_code.skill_activated"},"attributes":[{"key":"session.id","value":{"stringValue":"%s"}},{"key":"event.name","value":{"stringValue":"skill_activated"}},{"key":"skill.name","value":{"stringValue":"%s"}},{"key":"invocation_trigger","value":{"stringValue":"%s"}}],"traceId":"","spanId":""}' \
      "$1" "$2" "$3" "$4"
  }
  printf '{"resourceLogs":[{"scopeLogs":[{"logRecords":[%s,%s]}]}]}\n' \
    "$(rec 1793520000 s1 tdd:principles claude-proactive)" "$(rec 1793523600 s1 custom_skill user-slash)" >"$STORE/cc-logs.json"
  out="$(CC_OTEL_STORE="$STORE" bash "$SCRIPT" --config-dir "$CFG" 2>"$TMP/err")"
  assert_contains "auto reads skill_activated from the OTEL store" "$out" '{"ts":"2026-11-01T08:00:00Z","skill":"tdd:principles","session_id":"s1","invocation_trigger":"claude-proactive","source":"otel"}'
  assert_contains "…keeps the redaction placeholder for the reader to withhold" "$out" '"skill":"custom_skill"'
  assert_not_contains "…and reads no transcript when OTEL has rows" "$out" '"source":"transcript"'
  assert_contains "…and says so" "$(cat "$TMP/err")" "read the OTEL store"
else
  skip_case "duckdb not found: OTEL cases"
fi

printf '\n%d case(s), %d failed\n' "$CASE_NUM" "$FAILED"
((FAILED == 0))
