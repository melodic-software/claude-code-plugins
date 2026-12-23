#!/usr/bin/env bash
# test-scope: plugins/improvement/skills/find/scripts/ci-health.mjs plugins/improvement/skills/find/scripts/stage1-lib.mjs plugins/improvement/skills/find/scripts/fixtures/github-actions-workflow-runs.json docs/contracts/candidate-handoff/candidate-handoff.schema.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/ci-health.test.mjs"
