#!/usr/bin/env bash
# Turns: user_prompt events less mid-turn ones (https://code.claude.com/docs/en/changelog#2-1-325).
# Tokens: claude_code.token.usage by type. No price: it reads no cost metric or cost attribute.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OTEL_DIR="$SCRIPT_DIR/../otel"
OTEL_PROG="item-rollup"
# shellcheck source=plugins/harness-ops/skills/observability/otel/otel-sql.sh
source "$OTEL_DIR/otel-sql.sh"
# shellcheck source=plugins/harness-ops/skills/observability/otel/handoff.sh
source "$OTEL_DIR/handoff.sh"

usage() {
  cat <<'EOF'
/observability items: tokens and turns per work item from the hot OTEL store. Read-only.

Usage:
  bash item-rollup.sh [--session-map FILE] [--repo DIR] [--json] [--unattended]

  --session-map FILE  one `<ccr.session.id><TAB><item URL>` per line, for rows without
                      autonomy.work_item.url ('#' and blank lines skipped)
  --repo DIR          read root for default OTEL store discovery and repo identity
  --json              emit structured JSON (with --unattended, emits candidate-handoff/v1)
  --unattended        strictly read-only; with --json emits candidate-handoff/v1 and exits 0

Exit: 0 rendered (or envelope emitted under --unattended --json), 2 cannot evaluate (bad
arguments or map file, no duckdb, no store, no token or user_prompt rows, or a non-delta
token metric).
EOF
}

emit_json_gaps() {
  local gaps_csv="$1"
  if ((unattended == 1)); then
    obs_handoff_envelope "skills/observability/scripts/item-rollup.sh" "$REPO_ID" "" "$gaps_csv" "gap"
    exit 0
  fi
  printf '{"store":"%s","repo":"%s","items":[],"cloud_sessions":[],"ambiguous_cloud_sessions":[],"gaps":[%s]}\n' \
    "$(obs_json_escape "$store")" "$(obs_json_escape "$REPO_ID")" "$gaps_csv"
  exit 2
}

map=""
repo_dir=""
json_mode=0
unattended=0

while (($#)); do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --session-map)
      (($# >= 2)) || die "--session-map needs a file"
      map="$2"
      shift 2
      ;;
    --repo)
      (($# >= 2)) && [[ -n "$2" ]] || die "--repo needs a directory"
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
    *) die "unknown argument: $1 (see --help)" ;;
  esac
done

if [[ -n "$repo_dir" ]]; then
  [[ -d "$repo_dir" && -r "$repo_dir" ]] || die "--repo is not a readable directory: $repo_dir"
fi

readonly CCR_RE='^[A-Za-z0-9._-]+$'
readonly URL_RE='^https://[A-Za-z0-9._~:/@!$&()*+,;=%-]+$'
map_sql="CREATE TEMP TABLE file_map (ccr_session_id VARCHAR, item_url VARCHAR);"
if [[ -n "$map" ]]; then
  map="$(obs_resolve_repo_path "$repo_dir" "$map")"
  [[ -f "$map" && -r "$map" ]] || die "no readable session map at $map"
  values=()
  n=0
  while IFS=$'\t' read -r ccr url extra || [[ -n "$ccr" ]]; do
    n=$((n + 1))
    ccr="${ccr%$'\r'}"
    url="${url%$'\r'}"
    [[ -z "$ccr" && -z "$url" || "$ccr" == \#* ]] && continue
    [[ -z "${extra:-}" && "$ccr" =~ $CCR_RE && "$url" =~ $URL_RE && "$url" != */ ]] ||
      die "session map line $n is not <ccr.session.id><TAB><https item URL, no query, fragment or trailing slash>"
    values+=("('$ccr', '$url')")
  done <"$map"
  if ((${#values[@]})); then
    map_sql+=" INSERT INTO file_map VALUES $(
      IFS=,
      printf '%s' "${values[*]}"
    );"
  fi
fi

store=""
otel_store_to store "$repo_dir"
REPO_ID="$(obs_repo_identity "${repo_dir:-$PWD}")"

missing_gaps=""
for f in cc-metrics.json cc-logs.json; do
  if [[ ! -f "$store/$f" ]]; then
    if ((json_mode == 1)); then
      obs_csv_append missing_gaps "$(obs_handoff_gap "otel-store-absent" "$store/$f" "no OTEL store file at $store/$f")"
    else
      die "no store file at $store/$f"
    fi
  fi
done
if [[ -n "$missing_gaps" ]]; then
  emit_json_gaps "$missing_gaps"
fi

if ! command -v duckdb >/dev/null 2>&1; then
  if ((json_mode == 1)); then
    emit_json_gaps "$(obs_handoff_gap "tool-missing" "duckdb" "duckdb is not on PATH; cannot query OTEL store")"
  fi
  die "duckdb not found"
fi

err="$(mktemp)"
trap 'rm -f "$err"' EXIT
rows="$(CC_OTEL_STORE="$SCRIPT_DIR/.no-store" duckdb -list -noheader -separator $'\t' -nullvalue '' \
  -init "$(sql_path "$OTEL_DIR/cc-otel.sql")" \
  -c "SET VARIABLE metrics_src = '$(sql_path "$store/cc-metrics.json")';
SET VARIABLE logs_src = '$(sql_path "$store/cc-logs.json")';
$map_sql
$(cat "$OTEL_DIR/item-rollup.sql")" 2>"$err" | tr -d '\r')"
if ! grep -q '^checked'$'\t' <<<"$rows" || ! grep -q '^done'$'\t' <<<"$rows"; then
  tail -n 5 "$err" >&2
  if ((json_mode == 1)); then
    emit_json_gaps "$(obs_handoff_gap "telemetry-query-failed" "$store" "duckdb query failed on OTEL store at $store")"
  fi
  die "duckdb query failed"
fi

if ((json_mode == 0)); then
  printf '%s\n' "$rows" | STORE="$store" awk -F'\t' '
function width(s, w) { return length(s) > w ? length(s) : w }
function label(s) { return s == "" ? "(no item)" : s }
$1 == "temporality" { bad = bad sprintf("  %s: aggregationTemporality %s\n", $2, $3) }
$1 == "item" {
  n++; row[n] = $0
  it = label($2)
  if (!(it in seen)) { seen[it] = 1; ni++; order[ni] = it }
  iw = width(it, iw)
  sessions[it] += $4; turns[it] += $5
  for (i = 6; i <= 9; i++) tok[it, i] += $i
  if ($3 != "") { cloud[it]++; nc++; cw = width($3, cw) }
}
$1 == "ambiguous" { amb = amb " " $2 }
END {
  if (bad != "") {
    printf "item-rollup: cannot sum cumulative metrics. Summing data points is valid for delta temporality only; the exporter sends\n%sSet OTEL_EXPORTER_OTLP_METRICS_TEMPORALITY_PREFERENCE=delta (the documented default).\n", bad > "/dev/stderr"
    exit 2
  }
  if (n == 0) {
    printf "item-rollup: no claude_code.token.usage or user_prompt rows in the hot store at %s.\n", ENVIRON["STORE"] > "/dev/stderr"
    exit 2
  }
  iw = width("item", iw)
  printf "Usage per work item (hot store %s)\n", ENVIRON["STORE"]
  print "Item: autonomy.work_item.url, or the ccr.session.id map for a cloud session without it. Turns: user_prompt events, less mid-turn messages. Tokens: claude_code.token.usage. No price.\n"
  fmt = "%-" iw "s  %8s  %5s  %6s  %10s  %10s  %12s  %13s  %12s\n"
  printf fmt, "item", "sessions", "cloud", "turns", "input", "output", "cacheRead", "cacheCreation", "tokens"
  for (k = 1; k <= ni; k++) {
    it = order[k]
    printf fmt, it, sessions[it], cloud[it] + 0, turns[it], tok[it, 6], tok[it, 7], tok[it, 8], tok[it, 9], tok[it, 6] + tok[it, 7] + tok[it, 8] + tok[it, 9]
  }
  if (nc > 0) {
    cw = width("ccr.session.id", cw)
    cfmt = "%-" iw "s  %-" cw "s  %6s  %10s  %10s  %12s  %13s\n"
    print "\nCloud sessions (grouped by item and ccr.session.id)"
    printf cfmt, "item", "ccr.session.id", "turns", "input", "output", "cacheRead", "cacheCreation"
    for (r = 1; r <= n; r++) {
      split(row[r], f, "\t")
      if (f[3] != "") printf cfmt, label(f[2]), f[3], f[5], f[6], f[7], f[8], f[9]
    }
  }
  if (amb != "")
    printf "\nLeft unattributed, tied to more than one item:%s\n", amb
}'
  exit $?
fi

agg="$(printf '%s\n' "$rows" | awk -F'\t' '
function label(s) { return s == "" ? "(no item)" : s }
$1 == "temporality" { bad = bad (bad ? "; " : "") $2 " aggregationTemporality=" $3 }
$1 == "item" {
  n++; row[n] = $0
  it = label($2)
  if (!(it in seen)) { seen[it] = 1; ni++; order[ni] = it }
  sessions[it] += $4; turns[it] += $5
  for (i = 6; i <= 9; i++) tok[it, i] += $i
  if ($3 != "") { cloud[it]++; nc++ }
}
$1 == "ambiguous" { na++; amb_list[na] = $2 }
END {
  if (bad != "") {
    printf "TEMPORALITY\t%s\n", bad
    exit
  }
  if (n == 0) {
    printf "EMPTY\n"
    exit
  }
  for (k = 1; k <= ni; k++) {
    it = order[k]
    total = tok[it, 6] + tok[it, 7] + tok[it, 8] + tok[it, 9]
    printf "ITEM\t%s\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d\n", it, sessions[it], cloud[it] + 0, turns[it], tok[it, 6], tok[it, 7], tok[it, 8], tok[it, 9], total
  }
  for (r = 1; r <= n; r++) {
    split(row[r], f, "\t")
    if (f[3] != "") printf "CLOUD\t%s\t%s\t%d\t%d\t%d\t%d\t%d\n", label(f[2]), f[3], f[5], f[6], f[7], f[8], f[9]
  }
  for (a = 1; a <= na; a++) printf "AMBIGUOUS\t%s\n", amb_list[a]
}')"

items_csv=""
cloud_csv=""
amb_csv=""
candidates_csv=""

while IFS=$'\t' read -r kind c1 c2 c3 c4 c5 c6 c7 c8 c9; do
  case "$kind" in
    TEMPORALITY)
      emit_json_gaps "$(obs_handoff_gap "non-delta-temporality" "$store/cc-metrics.json" "cannot sum cumulative metrics ($c1); set OTEL_EXPORTER_OTLP_METRICS_TEMPORALITY_PREFERENCE=delta")"
      ;;
    EMPTY)
      emit_json_gaps "$(obs_handoff_gap "no-telemetry-rows" "$store" "no claude_code.token.usage or user_prompt rows in hot store at $store")"
      ;;
    ITEM)
      item_json="$(printf '{"item":"%s","sessions":%s,"cloud":%s,"turns":%s,"input":%s,"output":%s,"cacheRead":%s,"cacheCreation":%s,"tokens":%s}' \
        "$(obs_json_escape "$c1")" "$c2" "$c3" "$c4" "$c5" "$c6" "$c7" "$c8" "$c9")"
      obs_csv_append items_csv "$item_json"
      if [[ "$c1" == "(no item)" ]]; then
        cand="$(printf '{"id":"unattributed-item-usage:no-item","dimension":"unattributed-item-usage","summary":"Unattributed telemetry usage with no autonomy.work_item.url (%s tokens, %s turns)","locations":[{"path":"."}],"evidence":"%s session(s) (%s cloud), %s turns, %s total tokens without work item attribution","rung":1,"confidence":"high","metrics":%s,"size_hint":"S","human_gated":false}' \
          "$c9" "$c4" "$c2" "$c3" "$c4" "$c9" "$item_json")"
        obs_csv_append candidates_csv "$cand"
      fi
      ;;
    CLOUD)
      c_json="$(printf '{"item":"%s","ccr_session_id":"%s","turns":%s,"input":%s,"output":%s,"cacheRead":%s,"cacheCreation":%s}' \
        "$(obs_json_escape "$c1")" "$(obs_json_escape "$c2")" "$c3" "$c4" "$c5" "$c6" "$c7")"
      obs_csv_append cloud_csv "$c_json"
      ;;
    AMBIGUOUS)
      obs_csv_append amb_csv "\"$(obs_json_escape "$c1")\""
      cand="$(printf '{"id":"ambiguous-session-attribution:%s","dimension":"ambiguous-session-attribution","summary":"Cloud session %s is tied to more than one work item","locations":[{"path":"."}],"evidence":"ccr.session.id %s maps to conflicting work item URLs","rung":1,"confidence":"high","metrics":{"ccr_session_id":"%s"},"size_hint":"S","human_gated":true}' \
        "$(obs_json_escape "$c1")" "$(obs_json_escape "$c1")" "$(obs_json_escape "$c1")" "$(obs_json_escape "$c1")")"
      obs_csv_append candidates_csv "$cand"
      ;;
    *) ;;
  esac
done <<<"$agg"

if ((unattended == 1)); then
  obs_handoff_envelope "skills/observability/scripts/item-rollup.sh" "$REPO_ID" "$candidates_csv" "" "ok"
  exit 0
fi

printf '{"store":"%s","repo":"%s","items":[%s],"cloud_sessions":[%s],"ambiguous_cloud_sessions":[%s]}\n' \
  "$(obs_json_escape "$store")" "$(obs_json_escape "$REPO_ID")" "$items_csv" "$cloud_csv" "$amb_csv"
