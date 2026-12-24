# shellcheck shell=bash
api_budget_library::export() {
  API_BUDGET_SCRIPT="$1/api-budget-library.bash"
  API_BUDGET_FORMAT=notice
  export API_BUDGET_SCRIPT API_BUDGET_FORMAT
  node "${BASH_SOURCE[0]%/*}/../../.github/scripts/lib/api-budget-library.mjs" "$API_BUDGET_SCRIPT"
}
