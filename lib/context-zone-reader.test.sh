#!/usr/bin/env bash
# test-scope: lib/package.json
set -euo pipefail
exec node --test --test-concurrency=4 "$(dirname "${BASH_SOURCE[0]}")/context-zone-reader.test.mjs"
