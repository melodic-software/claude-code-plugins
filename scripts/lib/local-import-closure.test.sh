#!/usr/bin/env bash
# test-scope: scripts/lib/local-import-closure.mjs scripts/lib/local-import-closure.test.mjs
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
if ! command -v node >/dev/null 2>&1; then
  echo "error: node not on PATH" >&2
  exit 2
fi
exec node --test "$SCRIPT_DIR/local-import-closure.test.mjs"
