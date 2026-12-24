#!/usr/bin/env bash

set -uo pipefail

usage() {
  cat <<'EOF'
permission-plane-lint.sh — find permission configuration that is written but never read.

Usage: permission-state.sh | permission-plane-lint.sh
       permission-plane-lint.sh [--help]

Emits "finding <severity> [<check>] <scope> <detail>" and a summary line.
Advisory: always exits 0 when it ran. Exit 2 means it could not run at all
(no scope records on input), never "nothing found".

Reads only. Never writes any settings file.
EOF
}

case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  "") ;;
  *)
    echo "ERROR: unknown argument '$1'" >&2
    exit 2
    ;;
esac

if ! command -v jq >/dev/null 2>&1; then
  echo "ERROR: jq required" >&2
  exit 2
fi

here="${BASH_SOURCE[0]%"${BASH_SOURCE[0]##*/}"}"
# shellcheck source=permission-records.sh
source "${here:-./}permission-records.sh" || exit 2
read_records "${BASH_SOURCE[0]%/*}/permission-state.sh" "lint"

for program in permission-records.awk permission-plane-lint.awk; do
  [[ -r "${here:-./}$program" ]] && continue
  echo "ERROR: cannot read ${here:-./}$program; reinstall the harness-config plugin" >&2
  exit 2
done
lint_out="$(printf '%s\n' "$records" | awk -f "${here:-./}permission-records.awk" -f "${here:-./}permission-plane-lint.awk")" || {
  echo "ERROR: no scope records on input — permission-plane-lint.sh will not report a clean plane it never read" >&2
  exit 2
}

printf '%s\n' "$lint_out"
