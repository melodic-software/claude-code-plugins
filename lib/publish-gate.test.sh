#!/usr/bin/env bash
# test-scope: lib/publish-gate.mjs shared-files.json .github/scripts/lib/pipeline-libraries.mjs
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/publish-gate.test.mjs"
