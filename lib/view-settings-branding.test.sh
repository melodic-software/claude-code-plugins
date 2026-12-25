#!/usr/bin/env bash
# test-scope: plugins/*/.claude-plugin/plugin.json lib/view-settings.fixtures.mjs scripts/plugin-bundles.d/*.txt scripts/plugin-bundles/package.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/view-settings-branding.test.mjs"
