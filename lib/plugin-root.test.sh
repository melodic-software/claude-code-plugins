#!/usr/bin/env bash
# test-scope: lib/plugin-root.mjs lib/plugin-root.test.mjs
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/plugin-root.test.mjs"
