#!/usr/bin/env bash
# Exit: 0 complete, 1 incomplete or malformed, 2 usage.
set -uo pipefail

usage() {
  cat <<'EOF'
collect-categories.sh — grade an audit-notes category ledger.

Usage:
  collect-categories.sh --notes <audit-notes.md>

Exit: 0 every required section is none, unresolved, not-applicable, or
findings with the required fields; 1 a section or field is missing or
malformed; 2 usage.
EOF
}

NOTES=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --notes)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --notes needs a file" >&2
        exit 2
      fi
      NOTES="$2"
      shift 2
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -z "$NOTES" ]]; then
  echo "ERROR: --notes is required" >&2
  usage >&2
  exit 2
fi
if [[ ! -f "$NOTES" ]]; then
  echo "ERROR: notes file not found: $NOTES" >&2
  exit 2
fi

DIR="$(cd "$(dirname "$NOTES")" && pwd -P)"
CYGPATH_OK=0
if command -v cygpath >/dev/null 2>&1 &&
  converted="$(cygpath -u -- "$DIR" 2>/dev/null)" && [[ -n "$converted" ]] &&
  resolved="$(realpath -m -- "$converted" 2>/dev/null)" && [[ -n "$resolved" ]]; then
  DIR="$resolved"
  CYGPATH_OK=1
fi

awk -v dir="$DIR" -v cygpath_ok="$CYGPATH_OK" -f "$(dirname "${BASH_SOURCE[0]}")/collect-categories.awk" -- "$NOTES"
