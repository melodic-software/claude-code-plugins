#!/usr/bin/env bash
# test-scope: plugins/themes/hooks/bedroom/pieces/*.ts plugins/themes/hooks/bedroom/core/*.ts plugins/themes/hooks/bedroom/scene/*.ts
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

exec node --test "$SCRIPT_DIR/piece-imports.test.mjs"
