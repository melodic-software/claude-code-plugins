#!/usr/bin/env bash
# test-scope: .github/scripts/pr-pipeline/check-merge-trigger.mjs .github/scripts/pr-pipeline/check-merge-trigger.test.mjs .github/scripts/pr-pipeline/fixtures/pull-request-sample.json .github/scripts/pr-pipeline/fixtures/workflow-run-sample.json .github/workflows/on-pull-request-merge.yml
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/check-merge-trigger.test.mjs"
