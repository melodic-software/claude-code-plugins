#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=../../actions/log-api-budget/api-budget.bash
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token

emit() {
  printf '%s=%s\n' "$1" "$2" >>"${GITHUB_OUTPUT:-/dev/null}"
}

skip() {
  local reason="$1"
  emit proceed false
  echo "Skipped factory unblock: $reason"
  exit 0
}

repo="${GITHUB_REPOSITORY:-}"
event="${EVENT_NAME:-}"
[[ "$repo" == */* ]] || {
  echo "::error::Missing GITHUB_REPOSITORY" >&2
  exit 1
}

wr_name="${WR_NAME:-}"
wr_event="${WR_EVENT:-}"
wr_conclusion="${WR_CONCLUSION:-}"
wr_head_sha="${WR_HEAD_SHA:-}"
pr_number=""

if [[ "$event" == "workflow_run" ]]; then
  [[ "${WR_HEAD_REPO:-}" == "$repo" ]] || skip "fork or mismatched head repository"
  [[ "$wr_head_sha" =~ ^[0-9a-f]{40}$ ]] || skip "missing valid workflow_run head SHA"
  case "$wr_event" in
    pull_request | pull_request_target) ;;
    *) skip "workflow_run event is $wr_event" ;;
  esac
  case "$wr_conclusion" in
    skipped | cancelled | neutral) skip "workflow_run conclusion is $wr_conclusion" ;;
    success)
      if [[ "$wr_name" == "PR Require Checks" ]]; then
        skip "PR Require Checks succeeded"
      fi
      ;;
    *) ;;
  esac
  if [[ "${WR_PR_NUMBER:-}" =~ ^[1-9][0-9]*$ ]]; then
    pr_number="$WR_PR_NUMBER"
  else
    pr_number="$(gh api "repos/$repo/commits/$wr_head_sha/pulls?per_page=10" |
      jq -r '[.[] | select(.state == "open")] | .[0].number // empty')"
    [[ "$pr_number" =~ ^[1-9][0-9]*$ ]] || skip "no open PR for $wr_head_sha"
  fi
elif [[ "$event" == "workflow_dispatch" ]]; then
  pr_number="${INPUT_PR:-}"
  [[ "$pr_number" =~ ^[1-9][0-9]*$ ]] || {
    echo "::error::Invalid pr-number input: $pr_number" >&2
    exit 1
  }
else
  skip "unsupported event $event"
fi

owner="${repo%%/*}"
name="${repo#*/}"
# shellcheck disable=SC2016
query='query($owner: String!, $repo: String!, $number: Int!) {
  repository(owner: $owner, name: $repo) {
    pullRequest(number: $number) {
      state
      isDraft
      isCrossRepository
      headRefOid
      headRepository { nameWithOwner }
      baseRepository { nameWithOwner }
      labels(first: 50) { pageInfo { hasNextPage } nodes { name } }
      reviewThreads(first: 100) { pageInfo { hasNextPage } nodes { isResolved } }
      comments(last: 30) { nodes { author { login } body } }
    }
  }
}'

gql="$(gh api graphql -F owner="$owner" -F repo="$name" -F "number=$pr_number" -f query="$query")"
readarray -t summary < <(jq -r --arg repo "$repo" '
  .data.repository.pullRequest as $pr |
  if $pr == null then "MISSING"
  else (
    $pr.state // "",
    ($pr.isDraft | tostring),
    ($pr.isCrossRepository or (($pr.headRepository.nameWithOwner // "") != $repo) or (($pr.baseRepository.nameWithOwner // "") != $repo) | tostring),
    $pr.headRefOid // "",
    ($pr.labels.pageInfo.hasNextPage | tostring),
    ([$pr.labels.nodes[]?.name | ascii_downcase | select(. == "needs-human" or . == "needs-owner-decision" or . == "security: outside-actor" or . == "do-not-merge" or . == "wip")] | length | tostring),
    ([($pr.reviewThreads.nodes // [])[] | select(.isResolved == false)] | length | tostring),
    ([($pr.comments.nodes // [])[] | select(.author.login == "github-actions" and ((.body // "") | contains("<!-- factory-pr-pipeline-verdict head=" + ($pr.headRefOid // "") + " -->")) and ((.body // "") | test("Factory PR Pipeline — `(hold|fail)`")))] | length | tostring)
  ) end' <<<"$gql")

[[ "${summary[0]:-MISSING}" != "MISSING" ]] || skip "PR #$pr_number not found"
pr_state="${summary[0]:-}"
is_draft="${summary[1]:-true}"
is_fork="${summary[2]:-true}"
head_sha="${summary[3]:-}"
labels_trunc="${summary[4]:-true}"
hold_count="${summary[5]:-0}"
unresolved_count="${summary[6]:-0}"
verdict_hold_count="${summary[7]:-0}"

[[ "$pr_state" == "OPEN" ]] || skip "PR #$pr_number state is $pr_state"
[[ "$is_fork" == "false" ]] || skip "PR #$pr_number is a fork"
[[ "$is_draft" == "false" ]] || skip "PR #$pr_number is draft"
[[ "$labels_trunc" == "false" ]] || skip "PR #$pr_number labels truncated"
[[ "$hold_count" == "0" ]] || skip "PR #$pr_number carries a hold label"

if [[ "$event" == "workflow_run" ]]; then
  [[ "$head_sha" == "$wr_head_sha" ]] || skip "workflow_run head $wr_head_sha is stale (PR head is $head_sha)"
  if [[ "$wr_name" == "Factory PR Pipeline" && "$wr_conclusion" == "success" && "$unresolved_count" == "0" && "$verdict_hold_count" == "0" ]]; then
    skip "Factory PR Pipeline passed cleanly with zero unresolved threads"
  fi
fi

emit proceed true
emit pr-number "$pr_number"
