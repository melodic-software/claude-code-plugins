#!/usr/bin/env bash
# Exit 0 = every row's Done box is marked (status=complete)
# Exit 1 = at least one row is unmarked (status=incomplete)
# Exit 2 = the ledger cannot be graded — missing, empty, no table, no rows, no
#          Done column, a short row, or a Done cell that is neither marked nor
#          unmarked — plus usage errors. FAIL CLOSED: a ledger this gate cannot
#          read is never reported as complete.

set -uo pipefail

usage() {
  cat <<'EOF'
Deterministic gate for a /discovery:research coverage ledger.
Usage: check-coverage-complete.sh <ledger-path>
  <ledger-path>  markdown ledger whose table has a Done column ([x] marked)
Output: rows=<n> unmarked=<m> status=<complete|incomplete>
Exit: 0 every row's Done box is marked; 1 at least one row is unmarked;
2 the ledger cannot be graded, or a usage error (fail closed).
EOF
}

ledger=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    -*)
      echo "error: unknown argument: $1" >&2
      exit 2
      ;;
    *)
      if [[ -n "$ledger" ]]; then
        echo "error: expected exactly one ledger path, got a second: $1" >&2
        exit 2
      fi
      ledger="$1"
      shift
      ;;
  esac
done

if [[ -z "$ledger" ]]; then
  echo "error: a ledger path is required" >&2
  exit 2
fi
if [[ ! -f "$ledger" ]]; then
  echo "error: ledger not found: $ledger" >&2
  exit 2
fi
if [[ ! -s "$ledger" ]]; then
  echo "error: ledger is empty: $ledger" >&2
  exit 2
fi

awk -f "$(dirname "${BASH_SOURCE[0]}")/coverage-complete.awk" -- "$ledger"
status=$?

case "$status" in
  0 | 1 | 2) exit "$status" ;;
  *)
    echo "error: grading failed unexpectedly (awk exit $status)" >&2
    exit 2
    ;;
esac
