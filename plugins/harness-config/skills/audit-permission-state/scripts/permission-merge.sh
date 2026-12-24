#!/usr/bin/env bash

set -uo pipefail

usage() {
  cat <<'EOF'
permission-merge.sh — compute the effective allow/ask/deny set with provenance.

Usage: permission-state.sh | permission-merge.sh [--merge-only]
       permission-merge.sh [--merge-only|--help]

  (no arg)      the input records, then the merge section
  --merge-only  the merge section alone
  --help        this message

Records: "effective <kind> scopes=<a,b> precedence_basis=<token> <rule text>",
"inert <kind> scopes=<a,b> outranked_by=<kind> <rule text>",
"carveout <kind> source=<scope>:<surface> [bare] <rule text>", and "CAVEAT: <text>".

With --merge-only the reader's own NOTE records are dropped, including the one
stating where the server-managed settings cache lives, except the one saying the
set can over-report a project file. Read both sections when
the question is what the machine's permission state actually is.

Reads only. Exits 2 when the input carries no scope records at all.
EOF
}

passthrough=1
case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  --merge-only) passthrough=0 ;;
  "") ;;
  *)
    echo "ERROR: unknown argument '$1'" >&2
    exit 2
    ;;
esac

here="${BASH_SOURCE[0]%"${BASH_SOURCE[0]##*/}"}"
# shellcheck source=permission-records.sh
source "${here:-./}permission-records.sh" || exit 2
read_records "${BASH_SOURCE[0]%/*}/permission-state.sh" "merge"

merged="$(printf '%s\n' "$records" | awk -v passthrough="$passthrough" -f "${here:-./}permission-records.awk" -f "${here:-./}permission-merge.awk")" || {
  echo "ERROR: no scope records on input — permission-merge.sh will not report an effective set it never read" >&2
  exit 2
}

printf '%s\n' "$merged"
