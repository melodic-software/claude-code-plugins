#!/usr/bin/env bash
# test-scope: plugins/discovery/agents/docs-fetcher.md plugins/discovery/hooks/hooks.json plugins/multi-agent/agents/docs-fetcher.md plugins/multi-agent/hooks/hooks.json scripts/plugin-bundles.d/contracts.txt scripts/plugin-bundles/package.json
set -euo pipefail
LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$LIB/../scripts/ensure-assembled-plugins.sh" ]] &&
  bash "$LIB/../scripts/ensure-assembled-plugins.sh" --should-use 2>/dev/null; then
  bash "$LIB/../scripts/ensure-assembled-plugins.sh" --all >/dev/null
fi
exec node --test "$LIB/docs-fetcher-gate.test.mjs"
