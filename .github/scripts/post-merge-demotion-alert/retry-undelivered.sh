#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=/dev/null
{ . .base/.github/actions/log-api-budget/api-budget.bash 2>/dev/null && api_budget_wrap_gh github-token; } || true
# shellcheck source=/dev/null
. .base/.github/scripts/post-merge-demotion-alert/handoff.bash
retry_undelivered
