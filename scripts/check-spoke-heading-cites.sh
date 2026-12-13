#!/usr/bin/env bash
set -euo pipefail

if ! command -v python3 >/dev/null 2>&1; then
  printf 'check-spoke-heading-cites: python3 is not on PATH\n' >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
exec python3 -I "$SCRIPT_DIR/check-spoke-heading-cites.py" "$@"
