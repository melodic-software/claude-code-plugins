#!/usr/bin/env bash
set -euo pipefail

bare_repo="${1:-}"
budget_dir="$(mktemp -d)"

if [[ -n "$bare_repo" && -d "$bare_repo" ]] &&
  git -C "$bare_repo" show "FETCH_HEAD:.github/actions/log-api-budget/api-budget.bash" >"$budget_dir/api-budget.bash" 2>/dev/null &&
  [[ -s "$budget_dir/api-budget.bash" ]]; then
  # shellcheck source=/dev/null
  if . "$budget_dir/api-budget.bash"; then
    api_budget_wrap_gh github-token
    trap 'api_budget_emit_stops; api_budget_emit github-token; api_budget_emit_calls github-token; api_budget_emit_content; api_budget_emit_routes github-token; rm -rf "$budget_dir"' EXIT
  else
    trap 'rm -rf "$budget_dir"' EXIT
  fi
else
  trap 'rm -rf "$budget_dir"' EXIT
fi

for attempt in 1 2 3; do
  if gh api --method POST "repos/${GITHUB_REPOSITORY:?}/statuses/${HEAD_SHA:?}" \
    -f state=pending -f context=ci-lanes \
    -f description="full run ${GITHUB_RUN_ID:-} in flight, testing ${GITHUB_SHA:-}" \
    -f target_url="${GITHUB_SERVER_URL:-}/${GITHUB_REPOSITORY:?}/actions/runs/${GITHUB_RUN_ID:-}" >/dev/null; then
    echo "Marked ci-lanes pending on ${HEAD_SHA:?}."
    exit 0
  fi
  if [[ "$attempt" -lt 3 ]]; then
    sleep "$((attempt * 5))"
  fi
done

echo "::error::could not mark ci-lanes pending on ${HEAD_SHA:?}; a contract-only run could carry an older verdict forward while this run is in flight."
exit 1
