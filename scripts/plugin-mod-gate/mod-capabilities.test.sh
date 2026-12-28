#!/usr/bin/env bash
# test-scope: scripts/fixtures/plugin-mod-gate/*.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/mod-capabilities.test.mjs"
