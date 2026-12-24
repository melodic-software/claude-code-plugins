#!/usr/bin/env bash

set -uo pipefail

usage() {
  cat <<'EOF'
managed-conformance.sh — report which managed intents are enforced vs loosenable.

Usage: permission-state.sh | managed-conformance.sh
       managed-conformance.sh [--help]

Emits "managed enforced <kind> <rule>", "managed loosenable <what> <detail>",
and a summary. Every rule string printed comes from a file that was read -- this
report never prescribes rules a policy should contain.

Reads only. Managed policy is read-only by construction: those are admin-write
OS locations or a claude.ai Owner role, so a plugin could not author them.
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

here="${BASH_SOURCE[0]%"${BASH_SOURCE[0]##*/}"}"
# shellcheck source=permission-records.sh
source "${here:-./}permission-records.sh" || exit 2
read_records "${BASH_SOURCE[0]%/*}/permission-state.sh" "report on"

report="$(printf '%s\n' "$records" | awk -f "${here:-./}permission-records.awk" -f "${here:-./}managed-conformance.awk")" || {
  echo "ERROR: no scope records on input — managed-conformance.sh will not report on a managed policy it never read" >&2
  exit 2
}

printf '%s\n' "$report"
