#!/usr/bin/env bash
# Exit codes: 0 clean, 1 findings, 2 usage/environment error.
set -euo pipefail

if (($# > 1)); then
  printf 'usage: %s [--check]\n' "${0##*/}" >&2
  exit 2
fi
if (($# == 1)) && [[ "$1" != "--check" ]]; then
  printf 'usage: %s [--check]\n' "${0##*/}" >&2
  exit 2
fi

if ! command -v python3 >/dev/null 2>&1; then
  printf 'check-skill-prose-rules: python3 is not on PATH\n' >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="${CHECK_DATA_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}" || exit 2
exec python3 -I "$SCRIPT_DIR/check-skill-prose-rules.py" "$ROOT"
