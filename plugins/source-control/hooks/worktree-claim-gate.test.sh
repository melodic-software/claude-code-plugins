#!/usr/bin/env bash
# test-scope: plugins/source-control/hooks/fixtures/worktree-claim-gate/* plugins/source-control/hooks/hooks.json plugins/source-control/lib/hook-enabled.mjs
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

exec node --test "$SCRIPT_DIR/worktree-claim-gate.test.mjs"
