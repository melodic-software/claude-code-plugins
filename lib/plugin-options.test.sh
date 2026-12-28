#!/usr/bin/env bash
# test-scope: lib/plugin-options.mjs lib/plugin-options.test.mjs
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/plugin-options.test.mjs"
