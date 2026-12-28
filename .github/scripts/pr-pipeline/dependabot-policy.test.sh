#!/usr/bin/env bash
# test-scope: .github/scripts/pr-pipeline/dependabot-policy.mjs .github/scripts/pr-pipeline/dependabot-policy.test.mjs .github/scripts/pr-pipeline/fixtures/dependabot-pr-21075.json .github/scripts/pr-pipeline/fixtures/dependabot-pr-21082.json scripts/plugin-bundles/package.json shared-files.json shared-files.mjs .github/scripts/lib/pipeline-libraries.mjs
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/dependabot-policy.test.mjs"
