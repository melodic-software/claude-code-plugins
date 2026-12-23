# shellcheck shell=bash
if [[ -r "${API_BUDGET_SCRIPT:-}" ]]; then
  # shellcheck source=/dev/null
  . "$API_BUDGET_SCRIPT"
else
  printf '%s\n' "${BASH_SOURCE[0]}: the API rate guard is off, because API_BUDGET_SCRIPT ('${API_BUDGET_SCRIPT:-}') names no readable file. Fix: run melodic-software/ci-workflows/.github/actions/setup-api-budget@main earlier in this job. Not a fix: copying the library here or hiding this line." |
    tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}" >&2
  return 1
fi
