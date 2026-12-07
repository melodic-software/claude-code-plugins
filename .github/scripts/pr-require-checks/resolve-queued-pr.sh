#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GITHUB_REPOSITORY="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
RUNNER_TEMP="${RUNNER_TEMP:?RUNNER_TEMP is required}"
GITHUB_OUTPUT="${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
QUEUED_PR_WAIT_SECONDS="${QUEUED_PR_WAIT_SECONDS:?QUEUED_PR_WAIT_SECONDS is required}"

# shellcheck source=../../actions/log-api-budget/api-budget.bash
! . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" || api_budget_wrap_gh github-token
# shellcheck source=rate-stop.bash
. "$SCRIPT_DIR/rate-stop.bash"
# shellcheck source=retry-call.bash
. "$SCRIPT_DIR/retry-call.bash"

if [[ ! "${QUEUE_HEAD_REF:-}" =~ /pr-([0-9]+)-[0-9a-f]{40}$ ]]; then
  echo "::error::Cannot read a pull request number from the merge group's head ref '${QUEUE_HEAD_REF:-}'."
  exit 1
fi
number="${BASH_REMATCH[1]}"

read_pr() { gh api "repos/$GITHUB_REPOSITORY/pulls/$number" >"$RUNNER_TEMP/queued-pr.json"; }
set +e
retry_call --read "$QUEUED_PR_WAIT_SECONDS" read_pr
retry_rc=$?
set -e
if ((retry_rc != 0)); then
  echo "::error::Could not read queued pull request #$number: ${retry_call_unknown:-}."
  exit 1
fi

pr="$(cat "$RUNNER_TEMP/queued-pr.json")"
author="$(jq -r '.user.login' <<<"$pr")"
head_sha="$(jq -r '.head.sha' <<<"$pr")"
head_ref="$(jq -r --arg repo "$GITHUB_REPOSITORY" 'if .head.repo.full_name == $repo then .head.ref else "" end' <<<"$pr")"
git fetch --no-tags origin "$head_sha"
echo "Queued pull request #$number by $author, head ${head_sha:0:9}${head_ref:+ on $head_ref}."
{
  echo "author=$author"
  echo "head_ref=$head_ref"
  echo "head_sha=$head_sha"
  echo "waited=${retry_call_waited:-0}"
} >>"$GITHUB_OUTPUT"
