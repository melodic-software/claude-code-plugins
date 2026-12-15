#!/usr/bin/env bash
# test-scope: automation.json .github/actions/setup-maintenance-write/action.yml .github/actions/setup-maintenance-write/resolve-factory-grant.mjs .github/actions/setup-maintenance-write/resolve-factory-grant.test.mjs lib/test-tmp.mjs
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/resolve-factory-grant.test.mjs"
