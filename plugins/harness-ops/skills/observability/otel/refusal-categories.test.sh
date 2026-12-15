#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR

# shellcheck source=../../../lib/test-helpers.sh
source "$SCRIPT_DIR/../../../lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

sql_path() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s\n' "$1"; fi
}

assistant() {
  local details=null
  [[ "$4" == - ]] || details="{\"type\":\"refusal\",\"category\":$4,\"explanation\":null}"
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"%s","role":"assistant","stop_reason":"%s","stop_details":%s}}\n' \
    "$1" "$2" "$3" "$details"
}

if command -v duckdb >/dev/null 2>&1; then
  {
    printf '{"type":"user","timestamp":"2026-06-01T00:00:00.000Z","message":{"role":"user","content":"hi"}}\n'
    assistant 2026-06-01T00:00:01.000Z msg_1 refusal '"cyber"'
    assistant 2026-06-01T00:00:02.000Z msg_1 refusal '"cyber"'
    assistant 2026-06-01T00:00:03.000Z msg_2 refusal '"cryptanalysis"'
    assistant 2026-06-01T00:00:04.000Z msg_3 refusal '"general_harms"'
    assistant 2026-06-01T00:00:05.000Z msg_4 refusal '"quantum_misuse"'
    assistant 2026-06-01T00:00:06.000Z msg_5 refusal null
    assistant 2025-06-01T00:00:00.000Z msg_6 refusal '"bio"'
    assistant 2026-06-01T00:00:07.000Z msg_7 end_turn -
  } >"$TMP/session.jsonl"
  refusal_sql="$(awk '/^-- refusals by category from transcripts/ { on = 1 } on && !/^--/ { print } on && /;$/ { exit }' \
    "$SCRIPT_DIR/../context/otel-queries.md" | sed "s/<SINCE_ISO>/2026-01-01T00:00:00Z/")"
  assert_eq "transcript refusals by category: an unknown category reads uncategorized; one count per message; window applies" \
    "cyber,1|cryptanalysis,1|bio,0|frontier_llm,0|reasoning_extraction,0|general_harms,1|null,1|uncategorized,1" \
    "$(CC_OTEL_STORE="$(sql_path "$TMP/no-store")" duckdb -csv -noheader -init "$(sql_path "$SCRIPT_DIR/cc-otel.sql")" \
      -cmd "SET VARIABLE src = '$(sql_path "$TMP/session.jsonl")';" -c "$refusal_sql" 2>/dev/null | tr -d '\r' | paste -sd'|')"
else
  skip_case "duckdb not found — skipping the transcript refusals-by-category query"
fi

printf '\n%d passed, %d failed\n' "$((CASE_NUM - FAILED))" "$FAILED"
[[ "$FAILED" -eq 0 ]]
