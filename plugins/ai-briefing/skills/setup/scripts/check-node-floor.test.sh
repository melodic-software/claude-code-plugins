#!/usr/bin/env bash
# test-scope: plugins/ai-briefing/skills/generate/output/build/package.json scripts/plugin-bundles/package.json
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUITE="$SELF_DIR/check-node-floor.test.mjs"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

node --test "$SUITE"
