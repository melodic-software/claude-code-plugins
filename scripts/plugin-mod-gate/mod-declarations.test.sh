#!/usr/bin/env bash
# test-scope: .claude-plugin/marketplace.json plugins/*/.claude-plugin/plugin.json plugins/*/hooks/hooks.json scripts/plugin-bundles.d/*.txt
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/mod-declarations.test.mjs"
