#!/usr/bin/env bash
# test-scope: plugins/*/.claude-plugin/plugin.json lib/view-settings.fixtures.mjs
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/view-settings-branding.test.mjs"
