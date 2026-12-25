#!/usr/bin/env bash
# test-scope: plugins/guardrails/core/dangerous-git-policy.mjs plugins/guardrails/core/git-resolve.mjs plugins/guardrails/core/shell-parse.mjs
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

exec node --test "$SCRIPT_DIR/dangerous-git-launched-text.test.mjs"
