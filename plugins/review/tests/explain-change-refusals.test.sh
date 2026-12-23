#!/usr/bin/env bash
# test-scope: plugins/review/skills/explain-change/scripts/build-digest.mjs
# test-scope: plugins/review/skills/explain-change/scripts/repo-visibility.mjs
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

exec node --test "$SCRIPT_DIR/explain-change-refusals.test.mjs"
