#!/usr/bin/env bash
# test-scope: lib/hook-enabled.mjs lib/convention-home.fixtures.mjs lib/plugin-install-path.fixtures.mjs lib/plugin-options.mjs
set -euo pipefail
exec node --test --test-concurrency=4 "$(dirname "${BASH_SOURCE[0]}")/hook-enabled.test.mjs"
