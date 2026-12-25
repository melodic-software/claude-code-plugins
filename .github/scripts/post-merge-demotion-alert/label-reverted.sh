#!/usr/bin/env bash
set -euo pipefail

GITHUB_REPOSITORY="${GITHUB_REPOSITORY:-}"
REVERTED_PRS="${REVERTED_PRS:-}"

# shellcheck source=../../actions/log-api-budget/api-budget.bash
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token

failed=''
for n in $REVERTED_PRS; do
  if ! merged_at="$(gh api "repos/$GITHUB_REPOSITORY/issues/$n" --jq '.pull_request.merged_at // ""')"; then
    echo "::error::could not read #$n"
    failed=1
  elif [[ -z "$merged_at" ]]; then
    echo "#$n is not a merged pull request: not labeled"
  elif gh api -X POST "repos/$GITHUB_REPOSITORY/issues/$n/labels" -f 'labels[]=post-merge: reverted' >/dev/null; then
    echo "labeled #$n"
  else
    echo "::error::could not label #$n"
    failed=1
  fi
done
[[ -z "$failed" ]]
