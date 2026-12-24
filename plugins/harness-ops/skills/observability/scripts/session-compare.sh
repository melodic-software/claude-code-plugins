#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OTEL_DIR="$SCRIPT_DIR/../otel"
OTEL_PROG=session-compare
# shellcheck source=../otel/otel-sql.sh
source "$OTEL_DIR/otel-sql.sh"

usage() {
  cat <<'EOF'
/observability compare: one task run as two sessions, side by side from the OTEL store. Read-only.

Usage:
  bash session-compare.sh <session-a> <session-b>

  Each id is a session.id as the OTEL store records it (letters, digits, '.', '_', '-').

Exit: 0 rendered, 2 cannot evaluate (bad arguments, no duckdb, no store, a session with no
token or cost metric rows, or a non-delta token or cost metric).
EOF
}

ids=()
for arg in "$@"; do
  case "$arg" in
    -h | --help)
      usage
      exit 0
      ;;
    *)
      [[ "$arg" =~ ^[A-Za-z0-9._-]+$ ]] || die "not a session id: $arg (letters, digits, '.', '_', '-')"
      ids+=("$arg")
      ;;
  esac
done
((${#ids[@]} == 2)) || die "needs exactly two session ids (see --help)"
[[ "${ids[0]}" != "${ids[1]}" ]] || die "needs two different sessions"

store=""
otel_store_to store
for f in cc-metrics.json cc-logs.json; do
  [[ -f "$store/$f" ]] || die "no store file at $store/$f"
done
command -v duckdb >/dev/null 2>&1 || die "duckdb not found"

err="$(mktemp)"
trap 'rm -f "$err"' EXIT
rows="$(otel_query "SET VARIABLE metrics_src = '$(sql_path "$store/cc-metrics.json")';
SET VARIABLE logs_src = '$(sql_path "$store/cc-logs.json")';
SET VARIABLE a = '${ids[0]}';
SET VARIABLE b = '${ids[1]}';
$(cat "$OTEL_DIR/session-compare.sql")" 2>"$err")"
if [[ "$(grep -c '^cost'$'\t' <<<"$rows")" != 2 ]] || ! grep -q '^checked'$'\t' <<<"$rows"; then
  tail -n 5 "$err" >&2
  die "duckdb query failed"
fi

context='Context: measure with https://code.claude.com/docs/en/monitoring-usage (token and cost counters); correlate: "What a task costs on Opus 5.5", https://claude.dev/blog/what-a-task-costs-on-opus-5-5/#measure-it-yourself'

# The store path rides in the environment: awk -v processes escapes, so Windows backslashes would change.
# https://pubs.opengroup.org/onlinepubs/9799919799/utilities/awk.html
printf '%s\n' "$rows" | STORE="$store" awk -F'\t' -v context="$context" -v a="${ids[0]}" -v b="${ids[1]}" -f "$SCRIPT_DIR/session-compare.awk"
