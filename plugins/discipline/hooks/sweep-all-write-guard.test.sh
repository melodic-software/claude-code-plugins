#!/usr/bin/env bash
# test-scope: plugins/discipline/hooks/hooks.json plugins/discipline/hooks/sweep-all-write-guard.mjs plugins/discipline/scripts/sweep-audit-guard.mjs
set -euo pipefail
node --test "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/sweep-all-write-guard.test.mjs"
