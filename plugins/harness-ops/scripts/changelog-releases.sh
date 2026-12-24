#!/usr/bin/env bash
# Exit: 0 parsed (zero rows when the body has no release marker); 3 invalid argument or unreadable file.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
err() { printf 'ERROR: %s\n' "$*" >&2; }
VERSION_RE='[0-9]+\.[0-9]+\.[0-9]+'

lo=""
hi=""
if [[ "${1:-}" == "--blocks" ]]; then
  if [[ "${2:-}" =~ ^v?($VERSION_RE)\.\.v?($VERSION_RE)$ ]]; then
    lo="${BASH_REMATCH[1]}" hi="${BASH_REMATCH[2]}"
  elif [[ "${2:-}" =~ ^v?($VERSION_RE)$ ]]; then
    lo="${BASH_REMATCH[1]}" hi="${BASH_REMATCH[1]}"
  else
    err "--blocks takes A..B or X, versions as X.Y.Z with an optional v prefix; got: ${2:-}"
    exit 3
  fi
  shift 2
fi
file="${1:--}"
if [[ $# -gt 1 || ("$file" != "-" && ! -r "$file") ]]; then
  err "usage: changelog-releases.sh [--blocks <A..B|X>] [<file>|-]"
  exit 3
fi

awk -v lo="$lo" -v hi="$hi" -f "$SCRIPT_DIR/changelog-releases.awk" -- "$file"
