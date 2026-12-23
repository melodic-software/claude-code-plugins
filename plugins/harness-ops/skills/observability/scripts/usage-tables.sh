#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OTEL_DIR="$SCRIPT_DIR/../otel"
OTEL_PROG=usage-tables
# shellcheck source=../otel/otel-sql.sh
source "$OTEL_DIR/otel-sql.sh"

usage() {
  cat <<'EOF'
/observability report: the "Token / cost" and "Cache health" tables from the OTEL store, hot and
cold tiers together. Read-only.

Usage:
  bash usage-tables.sh --since YYYY-MM-DD[THH:MM:SSZ]
  bash usage-tables.sh --session <session-id>

Exit: 0 rendered, 2 cannot evaluate (bad arguments, no duckdb, no store, metrics that are not
delta), 3 the store holds no token or cost row in scope or starts after --since. On 2 or 3 take the
Token / cost table from ccusage. A cold file written before the store kept temporality is summed as
delta.
EOF
}

since="1970-01-01T00:00:00Z" session=""
[[ $# == 1 && ("$1" == -h || "$1" == --help) ]] && {
  usage
  exit 0
}
(($# == 2)) || die "needs --since or --session (see --help)"
case "$1" in
  --since)
    [[ "$2" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}(T[0-9]{2}:[0-9]{2}:[0-9]{2}Z)?$ ]] || die "not a date: $2"
    since="$2"
    ;;
  --session)
    [[ "$2" =~ ^[A-Za-z0-9._-]+$ ]] || die "not a session id: $2"
    session="$2"
    ;;
  *) die "unknown argument: $1 (see --help)" ;;
esac

store=""
otel_store_to store
hot="" cold=""
[[ -s "$store/cc-metrics.json" ]] && hot="cc_metrics_from('$(sql_path "$store/cc-metrics.json")')"
compgen -G "$store/cold/cc-metrics-*.parquet" >/dev/null && cold="cc_metrics_cold(src := '$(sql_path "$store")/cold/cc-metrics-*.parquet')"
[[ -n "$hot$cold" || -f "$store/cc-metrics.json" ]] || die "no store file at $store/cc-metrics.json"
command -v duckdb >/dev/null 2>&1 || die "duckdb not found"
source=""
for tier in "$hot" "$cold"; do
  [[ -n "$tier" ]] || continue
  source+="${source:+ UNION ALL }SELECT event_time, session_id, metric_name, model, effort, attr_type, value, temporality FROM $tier"
done
if [[ -z "$source" ]]; then
  echo "usage-tables: the store is empty" >&2
  exit 3
fi

err="$(mktemp)"
trap 'rm -f "$err"' EXIT
rows="$(CC_OTEL_STORE="$SCRIPT_DIR/.no-store" duckdb -list -noheader -separator $'\t' -nullvalue '' \
  -init "$(sql_path "$OTEL_DIR/cc-otel.sql")" \
  -c "SET VARIABLE since = '${since%Z}'; SET VARIABLE session = '$session';
CREATE TEMP VIEW usage_source AS
$source;
$(cat "$OTEL_DIR/usage-tables.sql")" 2>"$err" | tr -d '\r')"
if ! grep -q '^done' <<<"$rows"; then
  tail -n 5 "$err" >&2
  die "duckdb query failed"
fi
bad="$(awk -F'\t' '$1 == "temporality" { printf "  %s: aggregationTemporality %s\n", $2, $3 }' <<<"$rows")"
if [[ -n "$bad" ]]; then
  echo "$bad" >&2
  die "cannot sum metrics that are not delta. Set OTEL_EXPORTER_OTLP_METRICS_TEMPORALITY_PREFERENCE=delta (the documented default)"
fi
first="$(awk -F'\t' '$1 == "first" { print $2 }' <<<"$rows")"
if ! grep -q '^row'$'\t' <<<"$rows"; then
  echo "usage-tables: the store holds no token or cost row in scope" >&2
  exit 3
fi
asks_for_everything=0
[[ -n "$session" || "$since" == 1970-01-01* ]] && asks_for_everything=1
starts="$first"
[[ "$since" == *T* ]] || starts="${first%%T*}"
if [[ "$asks_for_everything" == 0 && "$starts" > "$since" ]]; then
  echo "usage-tables: the store starts at $first, after $since, so its totals would be short" >&2
  exit 3
fi

awk -F'\t' '
function n(v) { return v >= 1000000 ? sprintf("%.1fM", v / 1000000) : v >= 1000 ? sprintf("%.1fK", v / 1000) : v + 0 }
function ratio(r, c) { return c > 0 ? sprintf("%.1f:1", r / c) : "no creation" }
$1 == "row" {
  t = t sprintf("| %s | %s | %s | %s | $%.2f |\n", $2, $3, n($4), n($5), $6)
  c = c sprintf("| %s | %s | %s | %s | %s |\n", $2, $3, n($7), n($8), ratio($7, $8))
  i += $4; o += $5; usd += $6; r += $7; w += $8
}
END {
  print "| Model | Effort | Input | Output | Cost USD |\n|---|---|---:|---:|---:|"
  printf "%s| **Total** | | **%s** | **%s** | **$%.2f** |\n\n", t, n(i), n(o), usd
  print "| Model | Effort | Cache read | Cache creation | Read : create |\n|---|---|---:|---:|---:|"
  printf "%s| **Total** | | **%s** | **%s** | **%s** |\n", c, n(r), n(w), ratio(r, w)
}' <<<"$rows"
echo
tiers="${hot:+hot}${hot:+${cold:+ and }}${cold:+cold}"
echo "Source: OTEL store, $tiers tier, from ${first}."
