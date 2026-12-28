#!/usr/bin/env bash
# test-scope: scripts/check-banned-suffixes.mjs scripts/check-banned-suffixes.test.mjs scripts/banned-suffix-baseline.txt
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/check-banned-suffixes.test.mjs"
