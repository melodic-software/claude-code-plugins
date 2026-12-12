#!/usr/bin/env bash
# test-scope: .github/scripts/factory-pr-pipeline/dependabot-policy.mjs .github/scripts/factory-pr-pipeline/dependabot-policy.test.mjs .github/scripts/factory-pr-pipeline/fixtures/dependabot-pr-21075.json .github/scripts/factory-pr-pipeline/fixtures/dependabot-pr-21082.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/dependabot-policy.test.mjs"
