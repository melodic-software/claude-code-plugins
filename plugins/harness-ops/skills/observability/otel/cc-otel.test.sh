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
HAS_DUCKDB=false
command -v duckdb >/dev/null 2>&1 && HAS_DUCKDB=true

STORE="$TMP/store"
mkdir -p "$STORE/cold"
INIT="$(sql_path "$SCRIPT_DIR/cc-otel.sql")"
q() {
  CC_OTEL_STORE="$(sql_path "$STORE")" duckdb -csv -noheader -init "$INIT" -c "$1" 2>/dev/null | tr -d '\r'
}

T1=1759400000000000000
attr() { printf ',{"key":"%s","value":{"%s":%s}}' "$1" "$2" "$3"; }

metric_point() {
  local a
  a="$(attr session.id stringValue '"s-1"')$(attr model stringValue '"m-x"')$(attr type stringValue '"input"')"
  [[ "$1" == - ]] || a+="$(attr effort stringValue "\"$1\"")"
  printf '{"attributes":[%s],"timeUnixNano":"%s","asInt":"%s"}' "${a#,}" "$T1" "$2"
}
printf '{"resourceMetrics":[{"scopeMetrics":[{"metrics":[{"name":"claude_code.token.usage","unit":"tokens","sum":{"dataPoints":[%s,%s],"aggregationTemporality":1}}]}]}]}\n' \
  "$(metric_point high 5)" "$(metric_point - 7)" >"$STORE/cc-metrics.json"

log_record() {
  local a
  a="$(attr session.id stringValue '"s-1"')$(attr event.name stringValue "\"$1\"")$2"
  printf '{"timeUnixNano":"%s","body":{"stringValue":"claude_code.%s"},"attributes":[%s]}' "$T1" "$1" "${a#,}"
}
printf '{"resourceLogs":[{"scopeLogs":[{"logRecords":[%s,%s,%s]}]}]}\n' \
  "$(log_record api_request "$(attr effort stringValue '"max"')$(attr cost_usd_micros intValue '"1500"')$(attr cost_usd doubleValue 0.0015)")" \
  "$(log_record plugin_loaded "$(attr has_hooks boolValue true)$(attr plugin.name stringValue '"first"')$(attr plugin.name stringValue '"second"')")" \
  "$(log_record user_prompt "$(attr workspace.host_paths arrayValue '{"values":[{"stringValue":"/w1"},{"stringValue":"/w2"}]}')")" \
  >"$STORE/cc-logs.json"

{
  printf '{"resourceSpans":[{"scopeSpans":[{"spans":[%s,%s]}]}]}\n' \
    "{\"traceId\":\"t1\",\"spanId\":\"a1\",\"name\":\"claude_code.llm_request\",\"startTimeUnixNano\":\"$T1\",\"endTimeUnixNano\":\"$T1\",\"attributes\":[{\"key\":\"session.id\",\"value\":{\"stringValue\":\"s-1\"}}$(attr effort stringValue '"low"')$(attr input_tokens intValue '"12"')]}" \
    "{\"traceId\":\"t1\",\"spanId\":\"a2\",\"name\":\"claude_code.tool\",\"startTimeUnixNano\":\"$T1\",\"endTimeUnixNano\":\"$T1\",\"attributes\":[{\"key\":\"session.id\",\"value\":{\"stringValue\":\"s-1\"}}$(attr file_path stringValue '"/f"')],\"events\":[{\"name\":\"tool.output\",\"timeUnixNano\":\"$T1\",\"attributes\":[{\"key\":\"output\",\"value\":{\"stringValue\":\"OUT\"}}]}]}"
} >"$STORE/cc-traces.json"

readonly OLD_LOG_COLS="event_time, session_id, event_name, tool_name, hook_name, decision, duration_ms, success, source, prompt_id, tool_use_id, terminal_type, event_sequence, trace_id, span_id, body, log_attributes_raw"
readonly OLD_METRIC_COLS="event_time, metric_name, metric_unit, value, session_id, model, attr_type, terminal_type, metric_attributes_raw"
readonly OLD_SPAN_COLS="span_time, end_time, trace_id, span_id, parent_span_id, span_name, session_id, span_type, tool_name, tool_use_id, prompt_id, model, user_prompt, success, duration_ms, span_attributes_raw"
cold() { sql_path "$STORE/cold/$1"; }
write_old_cold() {
  q "COPY (SELECT $OLD_LOG_COLS FROM cc_logs) TO '$(cold cc-logs-old.parquet)' (FORMAT PARQUET);
     COPY (SELECT $OLD_METRIC_COLS FROM cc_metrics) TO '$(cold cc-metrics-old.parquet)' (FORMAT PARQUET);
     COPY (SELECT $OLD_SPAN_COLS FROM cc_spans) TO '$(cold cc-traces-old.parquet)' (FORMAT PARQUET);" >/dev/null
}

if [[ "$HAS_DUCKDB" == true ]]; then
  assert_eq "metrics group by effort keeps an unset row" "high,5|unset,7" \
    "$(q "SELECT COALESCE(effort, 'unset'), sum(value)::BIGINT FROM cc_metrics GROUP BY 1 ORDER BY 1;" | paste -sd'|')"
  assert_eq "logs effort column" "max" "$(q "SELECT effort FROM cc_logs WHERE event_name = 'api_request';")"
  assert_eq "spans effort column" "low" "$(q "SELECT effort FROM cc_spans WHERE span_name = 'claude_code.llm_request';")"
else
  skip_case "duckdb not found — skipping hot effort reads"
fi

if [[ "$HAS_DUCKDB" == true ]]; then
  assert_eq "cost_usd_micros is BIGINT" "1500,BIGINT" "$(q "SELECT cost_usd_micros, typeof(cost_usd_micros) FROM cc_logs WHERE event_name = 'api_request';")"
  assert_eq "cost_usd is DOUBLE" "0.0015,DOUBLE" "$(q "SELECT cost_usd, typeof(cost_usd) FROM cc_logs WHERE event_name = 'api_request';")"
  assert_eq "has_hooks is BOOLEAN" "true,BOOLEAN" "$(q "SELECT has_hooks, typeof(has_hooks) FROM cc_logs WHERE event_name = 'plugin_loaded';")"
  assert_eq "duplicated key: the first value wins" "first" "$(q "SELECT plugin_name FROM cc_logs WHERE event_name = 'plugin_loaded';")"
  assert_eq "string array attribute is VARCHAR[]" "/w2,VARCHAR[]" "$(q "SELECT workspace_host_paths[2], typeof(workspace_host_paths) FROM cc_logs WHERE event_name = 'user_prompt';")"
  assert_eq "spans input_tokens is BIGINT" "12,BIGINT" "$(q "SELECT input_tokens, typeof(input_tokens) FROM cc_spans WHERE span_name = 'claude_code.llm_request';")"
  assert_eq "tool.output event attribute promoted on the tool span" "OUT,/f" "$(q "SELECT output, file_path FROM cc_spans WHERE span_name = 'claude_code.tool';")"
  assert_eq "raw attribute JSON still holds every span attribute" "1" "$(q "SELECT count(*) FROM cc_spans WHERE span_attributes_raw::VARCHAR LIKE '%\"file_path\"%';")"
else
  skip_case "duckdb not found — skipping typed column reads"
fi

if [[ "$HAS_DUCKDB" == true ]]; then
  for pair in logs:logs metrics:metrics spans:spans; do
    t="${pair%%:*}"
    hot="$(q "SELECT column_name || ' ' || column_type FROM (DESCRIBE SELECT * FROM cc_$t);" | paste -sd'|')"
    stub="$(q "SELECT column_name || ' ' || column_type FROM (DESCRIBE SELECT * FROM cc_${t}_cold_stub());" | paste -sd'|')"
    assert_eq "cc_${t}_cold_stub() matches cc_$t names, order and types" "$hot" "$stub"
  done
else
  skip_case "duckdb not found — skipping stub contract"
fi

if [[ "$HAS_DUCKDB" == true ]]; then
  write_old_cold
  assert_eq "cold-only group by effort over old files reads unset" "unset,12" \
    "$(q "SELECT COALESCE(effort, 'unset'), sum(value)::BIGINT FROM cc_metrics_cold() GROUP BY 1;")"
  assert_eq "positional hot+cold union of every column binds (logs)" "6" \
    "$(q "SELECT count(*) FROM (SELECT * FROM cc_logs UNION ALL SELECT * FROM cc_logs_cold());")"
  assert_eq "positional hot+cold union of every column binds (spans)" "4" \
    "$(q "SELECT count(*) FROM (SELECT * FROM cc_spans UNION ALL SELECT * FROM cc_spans_cold());")"
  assert_eq "hot+cold metrics grouped by effort" "high,5|unset,19" \
    "$(q "SELECT COALESCE(effort, 'unset'), sum(value)::BIGINT FROM (SELECT effort, value FROM cc_metrics UNION ALL SELECT effort, value FROM cc_metrics_cold()) GROUP BY 1 ORDER BY 1;" | paste -sd'|')"
else
  skip_case "duckdb not found — skipping all-old cold reads"
fi

if [[ "$HAS_DUCKDB" == true ]]; then
  q "COPY (SELECT * FROM cc_metrics) TO '$(cold cc-metrics-new.parquet)' (FORMAT PARQUET);
     COPY (SELECT * FROM cc_logs) TO '$(cold cc-logs-new.parquet)' (FORMAT PARQUET);" >/dev/null
  assert_eq "mixed cold metrics keep the new file's effort" "high,5|unset,19" \
    "$(q "SELECT COALESCE(effort, 'unset'), sum(value)::BIGINT FROM cc_metrics_cold() GROUP BY 1 ORDER BY 1;" | paste -sd'|')"
  assert_eq "mixed cold logs read both files" "6" "$(q "SELECT count(*) FROM cc_logs_cold();")"
  assert_eq "mixed cold logs: promoted column NULL only for the old file's rows" "1" \
    "$(q "SELECT count(*) FROM cc_logs_cold() WHERE cost_usd_micros = 1500;")"
  assert_eq "mixed cold columns keep the hot order" \
    "$(q "SELECT column_name FROM (DESCRIBE SELECT * FROM cc_logs);" | paste -sd'|')" \
    "$(q "SELECT column_name FROM (DESCRIBE SELECT * FROM cc_logs_cold());" | paste -sd'|')"
else
  skip_case "duckdb not found — skipping mixed cold reads"
fi

if [[ "$HAS_DUCKDB" == true ]]; then
  DSTORE="$TMP/decisions"
  mkdir -p "$DSTORE"
  decision() { log_record tool_decision "$(attr tool_name stringValue "\"$1\"")$(attr decision stringValue "\"$2\"")$(attr source stringValue "\"$3\"")"; }
  printf '{"resourceLogs":[{"scopeLogs":[{"logRecords":[%s,%s,%s,%s]}]}]}\n' \
    "$(decision Monitor accept config)" "$(decision Monitor accept config)" \
    "$(decision Monitor accept config)" "$(decision Monitor reject hook)" >"$DSTORE/cc-logs.json"
  reject_rate_sql="$(awk '/^-- reject rate by tool/ { on = 1 } on && !/^--/ { print } on && /;$/ { exit }' \
    "$SCRIPT_DIR/../context/otel-queries.md" | sed "s/<SINCE_ISO>/1970-01-01/")"
  assert_eq "reject rate divides a source's rejects by every decision on the tool" "Monitor,hook,1,4,0.25" \
    "$(CC_OTEL_STORE="$(sql_path "$DSTORE")" duckdb -csv -noheader -init "$INIT" -c "$reject_rate_sql" 2>/dev/null | tr -d '\r')"
else
  skip_case "duckdb not found — skipping the reject-rate query"
fi

if [[ "$HAS_DUCKDB" == true ]]; then
  RSTORE="$TMP/refusals"
  mkdir -p "$RSTORE"
  refusal() {
    local a=""
    [[ "$1" == - ]] || a+="$(attr server_fallback_hop boolValue "$1")"
    [[ "$2" == - ]] || a+="$(attr has_category boolValue "$2")"
    [[ "$3" == - ]] || a+="$(attr category stringValue "\"$3\"")"
    log_record api_refusal "$a"
  }
  printf '{"resourceLogs":[{"scopeLogs":[{"logRecords":[%s,%s,%s,%s,%s,%s,%s,%s,%s]}]}]}\n' \
    "$(refusal false true cyber)" "$(refusal false true cyber)" "$(refusal false false -)" \
    "$(refusal false false -)" "$(refusal false true -)" "$(refusal false true quantum_misuse)" \
    "$(refusal true - -)" "$(refusal true - -)" \
    "$(log_record safety_event "$(attr category stringValue '"managed_policy"')")" >"$RSTORE/cc-logs.json"
  otel_query() {
    awk -v h="^-- $1" '$0 ~ h { on = 1 } on && !/^--/ { print } on && /;$/ { exit }' \
      "$SCRIPT_DIR/../context/otel-queries.md" | sed "s/<SINCE_ISO>/1970-01-01/"
  }
  run_otel() {
    CC_OTEL_STORE="$(sql_path "$RSTORE")" duckdb -csv -noheader -init "$INIT" -c "$1" 2>/dev/null | tr -d '\r' | paste -sd'|'
  }
  nf='not forwarded by Claude Code; counted under null'
  assert_eq "OTEL refusals by category: unsent categories read null, a sent one outside the union reads uncategorized, withheld apart, hops and safety_event excluded" \
    "cyber,2,|cryptanalysis,0,$nf|bio,0,|frontier_llm,0,|reasoning_extraction,0,|general_harms,0,$nf|null,2,|uncategorized,1,|withheld,1," \
    "$(run_otel "$(otel_query 'refusals by category from OTEL')")"
  assert_eq "OTEL fallback hops count only server_fallback_hop refusals" "2" \
    "$(run_otel "$(otel_query 'fallback hops in window')")"
else
  skip_case "duckdb not found — skipping the OTEL refusals-by-category query"
fi

# Sanitized transcript line; stop_reason and stop_details follow this until a real refusal replaces it:
# https://platform.claude.com/docs/en/build-with-claude/refusals-and-fallback#refusal-response
REFUSAL_CAPTURE="$SCRIPT_DIR/fixtures/transcript-refusal.capture.jsonl"
assistant() {
  local line sd='"stop_details":{"type":"refusal","category":"cyber","explanation":"EXPLANATION"}'
  line="$(sed -e "s/2026-06-01T00:00:01.000Z/$1/" -e "s/msg_fixture/$2/" "$REFUSAL_CAPTURE")"
  if [[ "$3" == refusal ]]; then
    line="${line/'"category":"cyber"'/"\"category\":$4"}"
  else
    line="${line/'"stop_reason":"refusal"'/"\"stop_reason\":\"$3\""}"
    line="${line/"$sd"/'"stop_details":null'}"
  fi
  printf '%s\n' "$line"
}

if [[ "$HAS_DUCKDB" == true ]]; then
  {
    assistant 2026-06-01T00:00:01.000Z msg_1 refusal '"cyber"'
    assistant 2026-06-01T00:00:02.000Z msg_1 refusal '"cyber"'
    assistant 2026-06-01T00:00:03.000Z msg_2 refusal '"cryptanalysis"'
    assistant 2026-06-01T00:00:04.000Z msg_3 refusal '"general_harms"'
    assistant 2026-06-01T00:00:05.000Z msg_4 refusal '"quantum_misuse"'
    assistant 2026-06-01T00:00:06.000Z msg_5 refusal null
    assistant 2025-06-01T00:00:00.000Z msg_6 refusal '"bio"'
    assistant 2026-06-01T00:00:07.000Z msg_7 end_turn -
  } >"$TMP/session.jsonl"
  transcript_sql="$(awk '/^-- refusals by category from transcripts/ { on = 1 } on && !/^--/ { print } on && /;$/ { exit }' \
    "$SCRIPT_DIR/../context/otel-queries.md" | sed "s/<SINCE_ISO>/2026-01-01T00:00:00Z/")"
  assert_eq "transcript refusals by category: an unknown category reads uncategorized; one count per message; window applies" \
    "cyber,1|cryptanalysis,1|bio,0|frontier_llm,0|reasoning_extraction,0|general_harms,1|null,1|uncategorized,1" \
    "$(CC_OTEL_STORE="$(sql_path "$TMP/no-store")" duckdb -csv -noheader -init "$INIT" \
      -cmd "SET VARIABLE src = '$(sql_path "$TMP/session.jsonl")';" -c "$transcript_sql" 2>/dev/null | tr -d '\r' | paste -sd'|')"
else
  skip_case "duckdb not found — skipping the transcript refusals-by-category query"
fi

printf '\n%d passed, %d failed\n' "$((CASE_NUM - FAILED))" "$FAILED"
[[ "$FAILED" -eq 0 ]]
