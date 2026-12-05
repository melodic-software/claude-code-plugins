#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=../../actions/log-api-budget/api-budget.bash
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token
# shellcheck source=./lib-verdict.sh
. "${BASH_SOURCE[0]%/*}/lib-verdict.sh"

emit() {
  printf '%s=%s\n' "$1" "$2" >>"${GITHUB_OUTPUT:-/dev/null}"
}

skip() {
  local reason="$1"
  emit proceed false
  echo "Skipped factory unblock: $reason"
  exit 0
}

is_trusted_feedback_author() {
  local login="${1:-}"
  local actor_type="${2:-}"
  local assoc="${3:-}"
  local assoc_upper="${assoc^^}"
  case "$assoc_upper" in
    OWNER | MEMBER | COLLABORATOR) return 0 ;;
  esac
  if [[ "$actor_type" == "Bot" ]]; then
    local base="${login,,}"
    base="${base%\[bot\]}"
    case "$base" in
      claude | chatgpt-codex-connector | github-actions | melodic-automation-lanes) return 0 ;;
    esac
  fi
  return 1
}

factory_pipeline_in_progress() {
  local runs_json active
  set +e
  runs_json="$(gh api "repos/$repo/actions/workflows/factory-pr-pipeline.yml/runs?head_sha=$head_sha&per_page=20" 2>/dev/null)"
  local runs_rc=$?
  set -e
  [[ "$runs_rc" -eq 0 && -n "$runs_json" ]] || return 1
  # shellcheck disable=SC2016
  active="$(jq -r --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" '
    any(.workflow_runs // [] | .[];
      .path == ".github/workflows/factory-pr-pipeline.yml"
      and .head_sha == $sha
      and .head_repository.full_name == $repo
      and (.event == "pull_request" or .event == "pull_request_target")
      and any(.pull_requests // [] | .[]; .number == $pr)
      and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/factory-pr-pipeline.yml@main" and .ref == "refs/heads/main")
      and (.status == "queued" or .status == "in_progress" or .status == "waiting" or .status == "pending" or .status == "requested"))
  ' <<<"$runs_json")"
  [[ "$active" == "true" ]]
}

paginate_unresolved_threads() {
  local page=1
  while [[ "$threads_has_next" == "true" && "$unresolved_count" == "0" && -n "$threads_cursor" && "$page" -lt 10 ]]; do
    page=$((page + 1))
    # shellcheck disable=SC2016
    local threads_query='query($owner: String!, $repo: String!, $number: Int!, $cursor: String!) {
      repository(owner: $owner, name: $repo) {
        pullRequest(number: $number) {
          reviewThreads(first: 100, after: $cursor) {
            pageInfo { hasNextPage endCursor }
            nodes { isResolved }
          }
        }
      }
    }'
    local page_gql
    page_gql="$(gh api graphql -F owner="$owner" -F repo="$name" -F "number=$pr_number" -F cursor="$threads_cursor" -f query="$threads_query")"
    local -a page_info
    readarray -t page_info < <(jq -r '
      .data.repository.pullRequest.reviewThreads as $rt |
      ([($rt.nodes // [])[] | select(.isResolved == false)] | length | tostring),
      ($rt.pageInfo.hasNextPage // false | tostring),
      ($rt.pageInfo.endCursor // "")
    ' <<<"$page_gql")
    unresolved_count="${page_info[0]:-0}"
    threads_has_next="${page_info[1]:-false}"
    threads_cursor="${page_info[2]:-}"
  done
}

repo="${GITHUB_REPOSITORY:-}"
event="${EVENT_NAME:-}"
[[ "$repo" == */* ]] || {
  echo "::error::Missing GITHUB_REPOSITORY" >&2
  exit 1
}

wr_run_id="${WR_RUN_ID:-}"
wr_run_path="${WR_RUN_PATH:-}"
wr_event="${WR_EVENT:-}"
wr_conclusion="${WR_CONCLUSION:-}"
wr_head_sha="${WR_HEAD_SHA:-}"
pr_head_sha="${PR_HEAD_SHA:-}"
review_state="${REVIEW_STATE:-}"
review_state="${review_state,,}"
review_commit_id="${REVIEW_COMMIT_ID:-}"
review_body_present="${REVIEW_BODY_PRESENT:-}"
pr_number=""

wr_run_attempt="1"
wr_suite_id=""
if [[ "$event" == "workflow_run" ]]; then
  case "$wr_run_path" in
    .github/workflows/factory-pr-pipeline.yml | .github/workflows/pr-require-checks.yml) ;;
    *) skip "unexpected workflow path $wr_run_path" ;;
  esac
  [[ "${WR_HEAD_REPO:-}" == "$repo" ]] || skip "fork or mismatched head repository"
  [[ "$wr_head_sha" =~ ^[0-9a-f]{40}$ ]] || skip "missing valid workflow_run head SHA"
  case "$wr_event" in
    pull_request | pull_request_target) ;;
    *) skip "workflow_run event is $wr_event" ;;
  esac
  case "$wr_conclusion" in
    skipped | cancelled | neutral) skip "workflow_run conclusion is $wr_conclusion" ;;
    success)
      if [[ "$wr_run_path" == ".github/workflows/pr-require-checks.yml" ]]; then
        skip "PR Require Checks succeeded"
      fi
      ;;
    *) ;;
  esac
  if [[ "$wr_run_path" == ".github/workflows/factory-pr-pipeline.yml" && "$wr_run_id" =~ ^[1-9][0-9]*$ ]]; then
    # shellcheck disable=SC2016
    run_json="$(gh api "repos/$repo/actions/runs/$wr_run_id" | jq -c --arg sha "$wr_head_sha" --arg repo "$repo" '
      select(.path == ".github/workflows/factory-pr-pipeline.yml"
        and .head_sha == $sha
        and .head_repository.full_name == $repo
        and (.event == "pull_request" or .event == "pull_request_target")
        and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/factory-pr-pipeline.yml@main" and .ref == "refs/heads/main")) // {}')"
    [[ "$run_json" != "{}" && -n "$run_json" ]] || skip "workflow_run $wr_run_id failed trusted factory-pr-pipeline verification"
    wr_run_attempt="$(jq -r '.run_attempt // 1' <<<"$run_json")"
    wr_suite_id="$(jq -r '.check_suite_id // empty' <<<"$run_json")"
  fi
  if [[ "${WR_PR_NUMBER:-}" =~ ^[1-9][0-9]*$ ]]; then
    pr_number="$WR_PR_NUMBER"
  else
    pr_number="$(gh api "repos/$repo/commits/$wr_head_sha/pulls?per_page=10" |
      jq -r '[.[] | select(.state == "open")] | .[0].number // empty')"
    [[ "$pr_number" =~ ^[1-9][0-9]*$ ]] || skip "no open PR for $wr_head_sha"
  fi
elif [[ "$event" == "pull_request_review" ]]; then
  [[ "${PR_HEAD_REPO:-}" == "$repo" ]] || skip "fork or mismatched head repository"
  [[ "${PR_HEAD_REF:-}" != gh-readonly-queue/* ]] || skip "merge queue branch"
  pr_number="${PR_NUMBER:-}"
  [[ "$pr_number" =~ ^[1-9][0-9]*$ ]] || skip "missing valid pull_request_review PR number"
  [[ "$pr_head_sha" =~ ^[0-9a-f]{40}$ ]] || skip "missing valid pull_request_review head SHA"
  case "$review_state" in
    commented | changes_requested) ;;
    *) skip "pull_request_review state is $review_state" ;;
  esac
  is_trusted_feedback_author "${REVIEW_AUTHOR_LOGIN:-}" "${REVIEW_AUTHOR_TYPE:-}" "${REVIEW_AUTHOR_ASSOC:-}" ||
    skip "pull_request_review author is not trusted feedback"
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
      author { __typename login ... on Bot { databaseId } }
      authorAssociation
      headRepository { nameWithOwner }
      baseRepository { nameWithOwner }
      labels(first: 50) { pageInfo { hasNextPage } nodes { name } }
      files(first: 100) { pageInfo { hasNextPage } nodes { path } }
      reviewThreads(first: 100) { pageInfo { hasNextPage endCursor } nodes { isResolved } }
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
    ((($pr.author.__typename // "") == "User" and ($pr.authorAssociation == "OWNER" or $pr.authorAssociation == "MEMBER" or $pr.authorAssociation == "COLLABORATOR"))
      or (($pr.author.__typename // "") == "Bot" and (($pr.author.login // "") == "melodic-automation-lanes" or (($pr.author.login // "") == "dependabot" and ($pr.author.databaseId // 0) == 49699333))) | tostring),
    ($pr.labels.pageInfo.hasNextPage | tostring),
    ([$pr.labels.nodes[]?.name | ascii_downcase | select(. == "needs-human" or . == "needs-owner-decision" or . == "security: outside-actor" or . == "do-not-merge" or . == "wip")] | length | tostring),
    ($pr.files.pageInfo.hasNextPage | tostring),
    ([($pr.reviewThreads.nodes // [])[] | select(.isResolved == false)] | length | tostring),
    ($pr.reviewThreads.pageInfo.hasNextPage // false | tostring),
    ($pr.reviewThreads.pageInfo.endCursor // "")
  ) end' <<<"$gql")

[[ "${summary[0]:-MISSING}" != "MISSING" ]] || skip "PR #$pr_number not found"
pr_state="${summary[0]:-}"
is_draft="${summary[1]:-true}"
is_fork="${summary[2]:-true}"
head_sha="${summary[3]:-}"
trusted_author="${summary[4]:-false}"
labels_trunc="${summary[5]:-true}"
hold_count="${summary[6]:-0}"
files_trunc="${summary[7]:-true}"
unresolved_count="${summary[8]:-0}"
threads_has_next="${summary[9]:-false}"
threads_cursor="${summary[10]:-}"
protected_files="$(jq -c '.data.repository.pullRequest.files.nodes // []' <<<"$gql" |
  node "${BASH_SOURCE[0]%/*}/dependabot-policy.mjs" --check-protected |
  jq -r '.count // 1')"

[[ "$pr_state" == "OPEN" ]] || skip "PR #$pr_number state is $pr_state"
[[ "$is_fork" == "false" ]] || skip "PR #$pr_number is a fork"
[[ "$is_draft" == "false" ]] || skip "PR #$pr_number is draft"
[[ "$trusted_author" == "true" ]] || skip "PR #$pr_number author is not trusted for auto-unblock"
[[ "$labels_trunc" == "false" ]] || skip "PR #$pr_number labels truncated"
[[ "$hold_count" == "0" ]] || skip "PR #$pr_number carries a hold label"
[[ "$files_trunc" == "false" ]] || skip "PR #$pr_number changed files list truncated"
[[ "$protected_files" == "0" ]] || skip "PR #$pr_number touches protected workflow or factory files"

if [[ "$event" == "workflow_run" ]]; then
  [[ "$head_sha" == "$wr_head_sha" ]] || skip "workflow_run head $wr_head_sha is stale (PR head is $head_sha)"
  if [[ "$wr_run_path" == ".github/workflows/pr-require-checks.yml" && "$wr_conclusion" == "failure" && "$wr_run_id" =~ ^[1-9][0-9]*$ ]]; then
    set +e
    prc_jobs="$(gh api "repos/$repo/actions/runs/$wr_run_id/jobs?per_page=100" 2>/dev/null)"
    prc_jobs_rc=$?
    set -e
    [[ "$prc_jobs_rc" -eq 0 && -n "$prc_jobs" ]] || prc_jobs='{}'
    # shellcheck disable=SC2016
    only_ci_status="$(jq -r '
      (.total_count // 999) as $total
      | (.jobs // []) as $jobs
      | [$jobs[] | select(.status != "completed" or (.conclusion != "success" and .conclusion != "skipped"))] as $failed
      | ($total <= 100 and ($failed | length) > 0 and all($failed[]; .name == "CI Status"))
    ' <<<"$prc_jobs")"
    if [[ "$only_ci_status" == "true" ]] && factory_pipeline_in_progress; then
      skip "PR Require Checks failed only on CI Status while Factory PR Pipeline is still in progress"
    fi
  fi
  if [[ "$wr_run_path" == ".github/workflows/factory-pr-pipeline.yml" && "$wr_conclusion" == "success" ]]; then
    paginate_unresolved_threads
    if [[ "$unresolved_count" == "0" && "$threads_has_next" == "false" ]]; then
      verdict_outcome="$(resolve_verdict_from_run "$repo" "$wr_run_id" "$wr_run_attempt" "$wr_suite_id" "$pr_number" "$wr_conclusion")"
      if [[ "$verdict_outcome" == "pass" ]]; then
        skip "Factory PR Pipeline passed cleanly with zero unresolved threads"
      fi
    fi
  fi
elif [[ "$event" == "pull_request_review" ]]; then
  [[ "$head_sha" == "$pr_head_sha" ]] || skip "pull_request_review head $pr_head_sha is stale (PR head is $head_sha)"
  if [[ -n "$review_commit_id" ]]; then
    [[ "$head_sha" == "$review_commit_id" ]] || skip "pull_request_review commit $review_commit_id is stale (PR head is $head_sha)"
  fi
  if [[ "$review_state" != "changes_requested" || "$review_body_present" == "false" ]]; then
    paginate_unresolved_threads
    if [[ "$unresolved_count" == "0" && "$threads_has_next" == "false" ]]; then
      skip "pull_request_review ($review_state) has zero unresolved threads"
    fi
  fi
  if factory_pipeline_in_progress; then
    skip "Factory PR Pipeline is still in progress for $head_sha"
  fi
fi

emit proceed true
emit pr-number "$pr_number"
