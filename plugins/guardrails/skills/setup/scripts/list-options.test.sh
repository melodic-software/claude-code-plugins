#!/usr/bin/env bash
# test-scope: plugins/guardrails/skills/setup/scripts/list-options.mjs plugins/guardrails/lib/plugin-options.mjs
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/list-options.test.mjs"
