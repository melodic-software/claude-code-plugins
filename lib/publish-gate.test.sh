#!/usr/bin/env bash
# test-scope: lib/publish-gate.mjs .github/scripts/lib/github-request-core.mjs .github/scripts/lib/standards-github-api-client/github-request-core.mjs
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/publish-gate.test.mjs"
