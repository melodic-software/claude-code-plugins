#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OTEL_DIR="$SCRIPT_DIR/../otel"
OTEL_PROG="hook-latency"
# shellcheck source=plugins/harness-ops/skills/observability/otel/otel-sql.sh
source "$OTEL_DIR/otel-sql.sh"
# shellcheck source=plugins/harness-ops/skills/observability/otel/handoff.sh
source "$OTEL_DIR/handoff.sh"

usage() {
  cat <<'EOF'
/observability latency: hook p95 against a budget and within-session latency growth, per
(lane, hook_event), from hook_execution_complete events in the OTEL logs store. Read-only.

Usage:
  bash hook-latency.sh [--days N | --since YYYY-MM-DD] [--budget EVENT=MS]...
                       [--min-fires N] [--min-sessions N] [--transcript PATH]...
                       [--repo DIR] [--json] [--unattended]

  --days N          window starts now minus N days (default 7)
  --since DATE      window starts DATE 00:00 UTC
  --budget EVENT=MS p95 budget in ms for EVENT; repeatable, overrides the defaults
  --min-fires N     fires one session needs on an event before its slope counts (default 20)
  --min-sessions N  sessions with a slope an event needs before it can be slope-flagged
                    (default 5, minimum 3)
  --transcript PATH with no duckdb or no store, read hook durations from this session
                    transcript instead (hook-transcript-timing.sh --latency); repeatable
  --repo DIR        read root for default OTEL store discovery and repo identity
  --json            emit structured JSON (with --unattended, emits candidate-handoff/v1)
  --unattended      strictly read-only; with --json emits candidate-handoff/v1 and exits 0

Exit: 0 nothing flagged (or envelope emitted under --unattended --json), 1 at least one row
flagged, 2 cannot evaluate (no duckdb, no store, or no hook_execution_complete rows in the window).
EOF
}

routes() {
  cat >&2 <<'EOF'
hook-latency: routes to hook latency:
  1. Turn telemetry on: CLAUDE_CODE_ENABLE_TELEMETRY=1 with OTEL_LOGS_EXPORTER=otlp to the
     collector at http://127.0.0.1:4318; see the observability skill's context/operator-setup.md.
  2. No telemetry needed: rerun with --transcript <session>.jsonl to read the stop_hook_summary
     records and sampled hook attachments in a session transcript; see
     /harness-ops:audit-performance, gotcha "Never time a hook by running it".
EOF
}

emit_json_gap() {
  local code="$1" surface="$2" detail="$3"
  local gap_obj
  gap_obj="$(obs_handoff_gap "$code" "$surface" "$detail")"
  if ((unattended == 1)); then
    obs_handoff_envelope "skills/observability/scripts/hook-latency.sh" "$REPO_ID" "" "$gap_obj" "gap"
    exit 0
  fi
  printf '{"store":"%s","repo":"%s","rows":[],"flagged":0,"gaps":[%s]}\n' \
    "$(obs_json_escape "$store")" "$(obs_json_escape "$REPO_ID")" "$gap_obj"
  exit 2
}

cannot_evaluate() {
  local msg="$1" gap_code="$2" gap_surface="$3"
  printf 'hook-latency: %s\n' "$msg" >&2
  if ((${#transcripts[@]})); then
    printf 'hook-latency: reading the transcript instead: lane unknown; sampled rows get no budget and no slope\n' >&2
    local pair pairs args=()
    IFS=, read -ra pairs <<<"$budgets"
    for pair in "${pairs[@]}"; do
      [[ -n "$pair" ]] && args+=(--budget "$pair")
    done
    [[ -n "$repo_dir" ]] && args+=(--repo "$repo_dir")
    ((json_mode == 1)) && args+=(--json)
    ((unattended == 1)) && args+=(--unattended)
    exec bash "$SCRIPT_DIR/hook-transcript-timing.sh" --latency "${args[@]}" -- "${transcripts[@]}"
  fi
  if ((json_mode == 1)); then
    emit_json_gap "$gap_code" "$gap_surface" "$msg"
  fi
  routes
  exit 2
}

budgets="Stop=2000,PostToolBatch=1500,UserPromptSubmit=1500,SubagentStop=1500,"
readonly KNOWN_EVENTS=" SessionStart Setup UserPromptSubmit UserPromptExpansion PreToolUse PermissionRequest PermissionDenied PostToolUse PostToolUseFailure PostToolBatch Notification MessageDisplay SubagentStart SubagentStop TaskCreated TaskCompleted Stop StopFailure TeammateIdle InstructionsLoaded ConfigChange CwdChanged DirectoryAdded FileChanged WorktreeCreate WorktreeRemove PreCompact PostCompact PreModelSwitch PostModelSwitch Elicitation ElicitationResult SessionEnd "
since_sql="make_timestamp(epoch_us(now())) - INTERVAL (7) DAY"
min_fires=20
min_sessions=5
transcripts=()
repo_dir=""
json_mode=0
unattended=0

while (($#)); do
  case "$1" in
    --days)
      [[ "${2:-}" =~ ^[0-9]+$ ]] || die "--days needs a whole number"
      since_sql="make_timestamp(epoch_us(now())) - INTERVAL ($2) DAY"
      shift 2
      ;;
    --since)
      [[ "${2:-}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "--since needs YYYY-MM-DD"
      since_sql="TIMESTAMP '$2 00:00:00'"
      shift 2
      ;;
    --budget)
      [[ "${2:-}" =~ ^([A-Za-z]+)=([0-9]+)$ ]] || die "--budget needs EVENT=MS"
      [[ "$KNOWN_EVENTS" == *" ${BASH_REMATCH[1]} "* ]] ||
        printf 'hook-latency: warning: %s is not a known hook event; its budget applies only if it appears\n' "${BASH_REMATCH[1]}" >&2
      budgets+="$2,"
      shift 2
      ;;
    --min-fires)
      [[ "${2:-}" =~ ^([2-9]|[1-9][0-9]+)$ ]] || die "--min-fires needs a whole number >= 2"
      min_fires="$2"
      shift 2
      ;;
    --transcript)
      [[ -n "${2:-}" ]] || die "--transcript needs a path"
      transcripts+=("$2")
      shift 2
      ;;
    --min-sessions)
      [[ "${2:-}" =~ ^([3-9]|[1-9][0-9]+)$ ]] || die "--min-sessions needs a whole number >= 3"
      min_sessions="$2"
      shift 2
      ;;
    --repo)
      [[ -n "${2:-}" ]] || die "--repo needs a directory"
      repo_dir="$2"
      shift 2
      ;;
    --json)
      json_mode=1
      shift
      ;;
    --unattended)
      unattended=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *) die "unknown argument: $1 (see --help)" ;;
  esac
done

if [[ -n "$repo_dir" ]]; then
  [[ -d "$repo_dir" && -r "$repo_dir" ]] || die "--repo is not a readable directory: $repo_dir"
fi

store=""
otel_store_to store "$repo_dir"
REPO_ID="$(obs_repo_identity "${repo_dir:-$PWD}")"

command -v duckdb >/dev/null 2>&1 || cannot_evaluate "duckdb not found" "tool-missing" "duckdb"
[[ -f "$store/cc-logs.json" ]] || cannot_evaluate "no logs store at $store/cc-logs.json" "otel-store-absent" "$store/cc-logs.json"

err="$(mktemp)"
trap 'rm -f "$err"' EXIT
if ! rows="$(CC_OTEL_STORE="$SCRIPT_DIR/.no-store" duckdb -list -noheader -separator $'\t' -nullvalue '' \
  -init "$(sql_path "$OTEL_DIR/cc-otel.sql")" \
  -c "SET VARIABLE src = '$(sql_path "$store/cc-logs.json")';
SET VARIABLE since = $since_sql;
SET VARIABLE min_fires = $min_fires;
$(cat "$OTEL_DIR/hook-latency.sql")" 2>"$err" | tr -d '\r')"; then
  tail -n 5 "$err" >&2
  if ((json_mode == 1)); then
    emit_json_gap "telemetry-query-failed" "$store/cc-logs.json" "duckdb query failed on $store/cc-logs.json"
  fi
  die "duckdb query failed"
fi

if ((json_mode == 0)); then
  printf '%s\n' "$rows" | STORE="$store" awk -F'\t' -v budgets="$budgets" -v min_sessions="$min_sessions" -v min_fires="$min_fires" '
BEGIN {
  n = split(budgets, pairs, ",")
  for (i = 1; i <= n; i++) if (split(pairs[i], kv, "=") == 2) budget[kv[1]] = kv[2]
  fmt = "%-1s %-8s %-18s %7s %6s %7s %7s %7s %6s %7s %5s  %s\n"
  flagged = 0
}
NR == 1 {
  if ($3 == "") {
    printf "hook-latency: no hook_execution_complete rows since %s UTC\n", $1 > "/dev/stderr"
    empty = 1
    exit
  }
  printf "Hook latency since %s UTC (store %s)\n", $1, ENVIRON["STORE"]
  if ($2 > $1)
    printf "warning: the oldest hot fire is %s UTC; older fires sit in the cold tier (clean compacts after --keep-days) and are not included.\n", $2
  print "p95 budgets: judgment, derived from docs/contracts/hook-budget/README.md '\''after at S=80 ms'\'' table; other events report-only."
  printf "slope flag (judgment): >= %s sessions with >= %s fires, sign-test z >= 1.645, median slope >= max(100 ms, 0.5 x p50).\n\n", min_sessions, min_fires
  printf fmt, "", "lane", "hook_event", "fires", "sess", "p50", "p95", "budget", "slope_n", "slope", "pos", "reason"
}
{
  b = ($4 in budget) ? budget[$4] : "n/a"
  reason = ""
  if (b != "n/a" && $8 + 0 > b + 0) reason = "p95>budget"
  sn = $9 + 0; pos = $11 + 0
  if (sn >= min_sessions && $10 != "") {
    z = (pos - sn / 2) / sqrt(sn / 4)
    floor_ms = 0.5 * $7; if (floor_ms < 100) floor_ms = 100
    if (z >= 1.645 && $10 + 0 >= floor_ms) reason = reason (reason ? "," : "") "slope"
  }
  if (reason != "") flagged++
  printf fmt, (reason ? "!" : ""), $3, $4, $5, $6, $7, $8, b, $9, ($10 == "" ? "-" : $10), $11, reason
}
END { exit(empty ? 2 : flagged ? 1 : 0) }'
  rc=$?
  ((rc == 2)) && routes
  exit "$rc"
fi

evaluated="$(printf '%s\n' "$rows" | awk -F'\t' -v budgets="$budgets" -v min_sessions="$min_sessions" '
BEGIN {
  n = split(budgets, pairs, ",")
  for (i = 1; i <= n; i++) if (split(pairs[i], kv, "=") == 2) budget[kv[1]] = kv[2]
}
NR == 1 {
  if ($3 == "") {
    printf "EMPTY\t%s\n", $1
    exit
  }
  printf "META\t%s\t%s\n", $1, $2
}
{
  b = ($4 in budget) ? budget[$4] : ""
  reason = ""
  if (b != "" && $8 + 0 > b + 0) reason = "p95>budget"
  sn = $9 + 0; pos = $11 + 0
  if (sn >= min_sessions && $10 != "") {
    z = (pos - sn / 2) / sqrt(sn / 4)
    floor_ms = 0.5 * $7; if (floor_ms < 100) floor_ms = 100
    if (z >= 1.645 && $10 + 0 >= floor_ms) reason = reason (reason ? "," : "") "slope"
  }
  printf "ROW\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", $3, $4, $5, $6, $7, $8, (b == "" ? "-" : b), $9, ($10 == "" ? "-" : $10), $11, (reason == "" ? "-" : reason)
}')"

since_utc=""
oldest_utc=""
cold_warn=0
flagged_count=0
rows_csv=""
candidates_csv=""
gaps_csv=""

while IFS=$'\t' read -r kind c1 c2 c3 c4 c5 c6 c7 c8 c9 c10 c11; do
  case "$kind" in
    EMPTY)
      emit_json_gap "no-telemetry-rows" "$store/cc-logs.json" "no hook_execution_complete rows since $c1 UTC"
      ;;
    META)
      since_utc="$c1"
      oldest_utc="$c2"
      if [[ -n "$oldest_utc" && -n "$since_utc" && "$oldest_utc" > "$since_utc" ]]; then
        cold_warn=1
        obs_csv_append gaps_csv "$(obs_handoff_gap "cold-tier-excluded" "$store/cold" "oldest hot fire is $oldest_utc UTC; fires before that sit in the cold tier and are excluded")"
      fi
      ;;
    ROW)
      lane="$c1"
      ev="$c2"
      fires="$c3"
      sess="$c4"
      p50="$c5"
      p95="$c6"
      b_val="$c7"
      [[ "$b_val" == "-" ]] && b_val=""
      sn="$c8"
      slope="$c9"
      [[ "$slope" == "-" ]] && slope=""
      pos="$c10"
      reason="$c11"
      [[ "$reason" == "-" ]] && reason=""
      b_json="${b_val:-null}"
      slope_json="${slope:-null}"
      reasons_json=""
      if [[ -n "$reason" ]]; then
        flagged_count=$((flagged_count + 1))
        IFS=, read -ra rparts <<<"$reason"
        for rp in "${rparts[@]}"; do
          obs_csv_append reasons_json "\"$(obs_json_escape "$rp")\""
        done
      fi
      flagged_bool="false"
      [[ -n "$reason" ]] && flagged_bool="true"
      row_json="$(printf '{"lane":"%s","hook_event":"%s","fires":%s,"sessions":%s,"p50_ms":%s,"p95_ms":%s,"budget_ms":%s,"slope_n":%s,"slope_ms":%s,"pos":%s,"flagged":%s,"reasons":[%s]}' \
        "$(obs_json_escape "$lane")" "$(obs_json_escape "$ev")" "${fires:-0}" "${sess:-0}" \
        "${p50:-0}" "${p95:-0}" "$b_json" "${sn:-0}" "$slope_json" "${pos:-0}" "$flagged_bool" "$reasons_json")"
      obs_csv_append rows_csv "$row_json"
      if [[ -n "$reason" ]]; then
        ev_detail="${fires} fires across ${sess} sessions since ${since_utc} UTC: p50=${p50}ms p95=${p95}ms budget=${b_val:-n/a} slope=${slope:-n/a} (${reason})"
        cand_json="$(printf '{"id":"hook-latency:%s:%s","dimension":"hook-latency","summary":"%s hook latency flagged (%s) in lane %s: p95 %s ms (p50 %s ms)","locations":[{"path":"."}],"evidence":"%s","rung":1,"confidence":"high","metrics":%s,"size_hint":"M","human_gated":false}' \
          "$(obs_json_escape "$lane")" "$(obs_json_escape "$ev")" \
          "$(obs_json_escape "$ev")" "$(obs_json_escape "$reason")" "$(obs_json_escape "$lane")" \
          "${p95:-0}" "${p50:-0}" "$(obs_json_escape "$ev_detail")" "$row_json")"
        obs_csv_append candidates_csv "$cand_json"
      fi
      ;;
    *) ;;
  esac
done <<<"$evaluated"

if [[ -z "$since_utc" ]]; then
  emit_json_gap "no-telemetry-rows" "$store/cc-logs.json" "no hook_execution_complete rows returned"
fi

if ((unattended == 1)); then
  status="ok"
  [[ -n "$gaps_csv" ]] && status="partial"
  obs_handoff_envelope "skills/observability/scripts/hook-latency.sh" "$REPO_ID" "$candidates_csv" "$gaps_csv" "$status"
  exit 0
fi

cold_bool="false"
((cold_warn == 1)) && cold_bool="true"
printf '{"since_utc":"%s","oldest_hot_utc":"%s","store":"%s","repo":"%s","cold_tier_warning":%s,"flagged":%s,"rows":[%s]}\n' \
  "$(obs_json_escape "$since_utc")" "$(obs_json_escape "$oldest_utc")" \
  "$(obs_json_escape "$store")" "$(obs_json_escape "$REPO_ID")" \
  "$cold_bool" "$flagged_count" "$rows_csv"
((flagged_count > 0)) && exit 1
exit 0
