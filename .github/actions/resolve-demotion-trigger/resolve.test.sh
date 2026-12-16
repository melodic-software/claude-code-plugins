#!/usr/bin/env bash
# test-scope: .github/actions/resolve-demotion-trigger/resolve.mjs .github/actions/resolve-demotion-trigger/resolve.test.mjs .github/actions/resolve-demotion-trigger/fixtures/workflow-run-sample.json .github/workflows/file-demotion-issues.yml
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/resolve.test.mjs"
