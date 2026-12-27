#!/usr/bin/env bash
# test-scope: lib/package.json lib/hook-enabled.mjs lib/convention-home.fixtures.mjs
set -euo pipefail
exec node --test --test-concurrency=4 "$(dirname "${BASH_SOURCE[0]}")/mod-hook-enabled.test.mjs"
