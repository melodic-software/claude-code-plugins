# shellcheck shell=bash
api_budget_library::export() {
  API_BUDGET_SCRIPT="$(node "${BASH_SOURCE[0]%/*}/../../.github/scripts/lib/api-budget-library.mjs")" || return 1
  API_BUDGET_FORMAT=notice
  export API_BUDGET_SCRIPT API_BUDGET_FORMAT
}
