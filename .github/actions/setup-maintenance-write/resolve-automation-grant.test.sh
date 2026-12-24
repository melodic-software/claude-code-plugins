#!/usr/bin/env bash
# test-scope: automation.json .github/actions/setup-maintenance-write/action.yml .github/actions/setup-maintenance-write/resolve-automation-grant.mjs .github/actions/setup-maintenance-write/resolve-automation-grant.test.mjs lib/test-tmp.mjs scripts/plugin-bundles/package.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/resolve-automation-grant.test.mjs"
