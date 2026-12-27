#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../actions/log-api-budget/api-budget.bash
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token
script_dir="$(cd -P -- "${BASH_SOURCE[0]%/*}" && pwd)"
exec node "$script_dir/../../capabilities/demotion-revert/run-revert-filer.ts" demotion
