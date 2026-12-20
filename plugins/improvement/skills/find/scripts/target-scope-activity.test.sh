#!/usr/bin/env bash
# test-scope: plugins/improvement/skills/find/scripts/target-scope-activity.mjs docs/contracts/target-scope/README.md plugins/improvement/reference/target-scope.md
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

exec node --test "$SCRIPT_DIR/target-scope-activity.test.mjs"
