#!/usr/bin/env bash
# test-scope: plugins/planning/scripts/setting.mjs plugins/planning/lib/config-cascade.mjs plugins/planning/lib/resolve-convention-home.sh plugins/planning/schemas/planning.schema.json plugins/planning/.claude-plugin/plugin.json
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

exec node --test "$SCRIPT_DIR/setting.test.mjs"
