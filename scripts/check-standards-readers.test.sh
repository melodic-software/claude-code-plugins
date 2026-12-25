#!/usr/bin/env bash
# test-scope: scripts/plugin-bundles/package.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/check-standards-readers.test.mjs"
