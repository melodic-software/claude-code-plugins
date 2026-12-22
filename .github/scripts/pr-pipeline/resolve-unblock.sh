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
  echo "Skipped PR unblock: $reason"
  exit 0
}

load_trusted_id_sets() {
  local actors_file="${TRUSTED_ACTORS_FILE:-}"
  local pipeline_file="${PIPELINE_CONFIG_FILE:-}"
  local extra_ids="${REVIEWER_IDS:-}"
  if [[ -z "$actors_file" || ! -r "$actors_file" ]]; then
    trusted_actor_ids_json="[]"
    trusted_feedback_ids_json="[]"
    return 0
  fi
  trusted_actor_ids_json="$(jq -c '
    if type == "object" and .version == 1 and (.actors | type == "array") then
      [.actors[] | select(type == "object" and (.id | type == "number") and .id >= 1 and (.id == (.id | floor))) | .id] | unique
    else [] end
  ' "$actors_file" 2>/dev/null || printf '[]')"
  local reviewer_ids_json="[]"
  if [[ -n "$pipeline_file" && -r "$pipeline_file" ]]; then
    local raw_line
    raw_line="$(awk '
      /^review-threads:[[:space:]]*$/ { in_rt = 1; next }
      in_rt && /^[^[:space:]#]/ { in_rt = 0 }
      in_rt && /^[[:space:]]+reviewer-ids:[[:space:]]*\[/ {
        sub(/^[^[]*\[/, "")
        sub(/\].*$/, "")
        print
        exit
      }
    ' "$pipeline_file")"
    if [[ -n "$raw_line" ]]; then
      reviewer_ids_json="$(printf '%s\n' "$raw_line" | tr ', ' '\n' | awk '/^[1-9][0-9]*$/' | jq -s -c 'unique')"
    fi
  fi
  local extra_json="[]"
  if [[ -n "$extra_ids" ]]; then
    extra_json="$(printf '%s\n' "$extra_ids" | tr ', ' '\n' | awk '/^[1-9][0-9]*$/' | jq -s -c 'unique')"
  fi
  trusted_feedback_ids_json="$(jq -n -c --argjson a "$trusted_actor_ids_json" --argjson r "$reviewer_ids_json" --argjson e "$extra_json" '($a + $r + $e) | unique')"
}

check_review_pipeline_in_progress() {
  fp_active="false"
  fp_latest_passed="false"
  local runs_json runs_rc candidates candidate c_id c_attempt c_suite c_conclusion c_outcome
  set +e
  runs_json="$(gh api "repos/$repo/actions/workflows/on-pull-request-review.yml/runs?head_sha=$head_sha&per_page=20" 2>/dev/null)"
  runs_rc=$?
  set -e
  if [[ "$runs_rc" -ne 0 || -z "$runs_json" ]]; then
    return 0
  fi
  # shellcheck disable=SC2016
  fp_active="$(jq -r --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" '
    [.workflow_runs // [] | .[] | select(
      .path == ".github/workflows/on-pull-request-review.yml"
      and .head_sha == $sha
      and .head_repository.full_name == $repo
      and (.event == "pull_request" or .event == "pull_request_target" or .event == "workflow_dispatch")
      and (((.pull_requests // []) | length == 0) or any(.pull_requests // [] | .[]; .number == $pr))
      and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main" and .ref == "refs/heads/main")
    )]
    | any(.[]; .status == "queued" or .status == "in_progress" or .status == "waiting" or .status == "pending" or .status == "requested")
    | tostring
  ' <<<"$runs_json")"
  if [[ "$fp_active" == "true" ]]; then
    return 0
  fi
  # shellcheck disable=SC2016
  candidates="$(jq -c --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" '
    [.workflow_runs // [] | .[] | select(
      .path == ".github/workflows/on-pull-request-review.yml"
      and .head_sha == $sha
      and .head_repository.full_name == $repo
      and (.event == "pull_request" or .event == "pull_request_target" or .event == "workflow_dispatch")
      and .status == "completed"
      and .conclusion != "skipped"
      and (((.pull_requests // []) | length == 0) or any(.pull_requests // [] | .[]; .number == $pr))
      and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main" and .ref == "refs/heads/main")
    )] | sort_by(.id) | reverse | .[]
  ' <<<"$runs_json")"
  while IFS= read -r candidate; do
    [[ -n "$candidate" ]] || continue
    c_id="$(jq -r '.id // empty' <<<"$candidate")"
    [[ -n "$c_id" ]] || continue
    c_attempt="$(jq -r '.run_attempt // 1' <<<"$candidate")"
    c_suite="$(jq -r '.check_suite_id // empty' <<<"$candidate")"
    c_conclusion="$(jq -r '.conclusion // empty' <<<"$candidate")"
    c_outcome="$(resolve_verdict_from_run --allow-noop-skipped "$repo" "$c_id" "$c_attempt" "$c_suite" "$pr_number" "$c_conclusion")"
    if [[ "$c_outcome" == "skipped" ]]; then
      continue
    fi
    if [[ "$c_outcome" == "pass" ]]; then
      fp_latest_passed="true"
    fi
    return 0
  done <<<"$candidates"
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
            nodes {
              isResolved
              comments(first: 1) {
                nodes {
                  author { __typename ... on User { databaseId } ... on Bot { databaseId } }
                }
              }
            }
          }
        }
      }
    }'
    local page_gql
    page_gql="$(gh api graphql -F owner="$owner" -F repo="$name" -F "number=$pr_number" -F cursor="$threads_cursor" -f query="$threads_query")"
    local -a page_info
    # shellcheck disable=SC2016
    readarray -t page_info < <(jq -r --argjson fids "$trusted_feedback_ids_json" '
      .data.repository.pullRequest.reviewThreads as $rt |
      ([($rt.nodes // [])[] | select(.isResolved == false and ((.comments.nodes[0].author.databaseId // 0) as $id | ($fids | index($id)) != null))] | length | tostring),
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

trusted_actor_ids_json="[]"
trusted_feedback_ids_json="[]"
load_trusted_id_sets
if [[ "$trusted_actor_ids_json" == "[]" ]]; then
  skip "trusted-actors list missing or unreadable"
fi

wr_run_id="${WR_RUN_ID:-}"
wr_run_path="${WR_RUN_PATH:-}"
wr_event="${WR_EVENT:-}"
wr_conclusion="${WR_CONCLUSION:-}"
wr_head_branch="${WR_HEAD_BRANCH:-}"
wr_head_sha="${WR_HEAD_SHA:-}"
pr_number=""
trigger_event="$event"

merge_unblock_options_json() {
  local extra="${1:-}"
  [[ -n "$extra" ]] || extra='{}'
  # shellcheck disable=SC2016
  jq -cn \
    --arg broker_url "${BROKER_URL:-}" \
    --arg broker_audience "${BROKER_AUDIENCE:-}" \
    --arg traceparent "${TRACEPARENT:-}" \
    --argjson extra "$extra" \
    '{
      "role": "automations",
      "config-path": "automation.json",
      "broker-url": $broker_url,
      "broker-audience": $broker_audience,
      "traceparent": $traceparent
    } + $extra'
}

resolve_merge_group_ejection() {
  case "$wr_conclusion" in
    failure | timed_out | action_required | startup_failure) ;;
    *) skip "merge_group workflow_run conclusion is $wr_conclusion" ;;
  esac
  [[ "$wr_run_id" =~ ^[1-9][0-9]*$ ]] || skip "missing valid merge_group workflow_run id"
  [[ -n "$wr_head_branch" ]] || skip "missing WR_HEAD_BRANCH for merge_group workflow_run"
  local classify_cli="${MERGE_QUEUE_CLASSIFY_CLI:-${BASH_SOURCE[0]%/*}/../../capabilities/merge-queue/run-classify-ejection.ts}"
  local mq_result decision_kind decision_pr decision_detail options_json
  mq_result="$(
    GITHUB_REPOSITORY="$repo" \
      GH_TOKEN="${GH_TOKEN:-}" \
      WR_RUN_ID="$wr_run_id" \
      WR_EVENT="$wr_event" \
      WR_CONCLUSION="$wr_conclusion" \
      WR_HEAD_BRANCH="$wr_head_branch" \
      WR_HEAD_SHA="$wr_head_sha" \
      TRUSTED_ACTOR_IDS_JSON="$trusted_actor_ids_json" \
      PIPELINE_CONFIG_FILE="${PIPELINE_CONFIG_FILE:-}" \
      node "$classify_cli"
  )"
  decision_kind="$(jq -r '.decision.kind // "ignore"' <<<"$mq_result")"
  decision_pr="$(jq -r '.decision.prNumber // ""' <<<"$mq_result")"
  decision_detail="$(jq -r '.decision.detail // .decision.reason // ""' <<<"$mq_result")"
  case "$decision_kind" in
    unblock)
      options_json="$(merge_unblock_options_json "$(jq -r '.optionsJson // "{}"' <<<"$mq_result")")"
      emit proceed true
      emit decision unblock
      emit pr-number "$decision_pr"
      emit trigger-event merge_group
      emit options-json "$options_json"
      exit 0
      ;;
    escalate)
      emit proceed false
      emit decision escalate
      emit pr-number "$decision_pr"
      emit trigger-event merge_group
      emit escalation-json "$(jq -c '.decision' <<<"$mq_result")"
      echo "Escalated merge_group ejection for PR #$decision_pr: $decision_detail"
      exit 0
      ;;
    route-release-blocker)
      emit proceed false
      emit decision route-release-blocker
      emit pr-number "$decision_pr"
      emit trigger-event merge_group
      emit route-json "$(jq -c '.decision' <<<"$mq_result")"
      echo "Routed merge_group ejection for PR #$decision_pr away from unblock-pull-request: $decision_detail"
      exit 0
      ;;
    *)
      emit decision ignore
      skip "${decision_detail:-merge_group ejection ignored}"
      ;;
  esac
}

wr_run_attempt="1"
wr_suite_id=""
if [[ "$event" == "workflow_run" ]]; then
  case "$wr_run_path" in
    .github/workflows/on-pull-request-review.yml | .github/workflows/pr-require-checks.yml | .github/workflows/on-review-signal.yml) ;;
    *) skip "unexpected workflow path $wr_run_path" ;;
  esac
  [[ "${WR_HEAD_REPO:-}" == "$repo" ]] || skip "fork or mismatched head repository"
  [[ "$wr_head_sha" =~ ^[0-9a-f]{40}$ ]] || skip "missing valid workflow_run head SHA"
  if [[ "$wr_run_path" == ".github/workflows/pr-require-checks.yml" && "$wr_event" == "merge_group" ]]; then
    resolve_merge_group_ejection
  fi
  if [[ "$wr_run_path" == ".github/workflows/on-review-signal.yml" ]]; then
    trigger_event="pull_request_review"
    [[ "$wr_event" == "pull_request_review" ]] || skip "on-review-signal event is $wr_event"
    [[ "$wr_conclusion" == "success" ]] || skip "on-review-signal conclusion is $wr_conclusion"
    [[ "$wr_run_id" =~ ^[1-9][0-9]*$ ]] || skip "missing valid on-review-signal workflow_run id"
    # shellcheck disable=SC2016
    signal_json="$(gh api "repos/$repo/actions/runs/$wr_run_id" | jq -c --arg sha "$wr_head_sha" --arg repo "$repo" '
      select(.path == ".github/workflows/on-review-signal.yml"
        and .head_sha == $sha
        and .head_repository.full_name == $repo
        and .event == "pull_request_review"
        and .conclusion == "success") // {}')"
    [[ "$signal_json" != "{}" && -n "$signal_json" ]] || skip "workflow_run $wr_run_id failed on-review-signal verification"
    # shellcheck disable=SC2016
    signal_actor_trusted="$(jq -r --argjson fids "$trusted_feedback_ids_json" '
      ((.triggering_actor.id // .actor.id // 0) as $id | ($fids | index($id)) != null)
    ' <<<"$signal_json")"
    [[ "$signal_actor_trusted" == "true" ]] || skip "untrusted review actor on on-review-signal run $wr_run_id"
  else
    case "$wr_event" in
      pull_request | pull_request_target | workflow_dispatch) ;;
      *) skip "workflow_run event is $wr_event" ;;
    esac
    if [[ "$wr_run_path" == ".github/workflows/pr-require-checks.yml" ]]; then
      case "$wr_conclusion" in
        failure | timed_out | action_required | startup_failure) ;;
        *) skip "PR Require Checks conclusion is $wr_conclusion" ;;
      esac
    else
      case "$wr_conclusion" in
        success | failure | timed_out | action_required) ;;
        *) skip "workflow_run conclusion is $wr_conclusion" ;;
      esac
    fi
    if [[ "$wr_run_path" == ".github/workflows/on-pull-request-review.yml" && "$wr_run_id" =~ ^[1-9][0-9]*$ ]]; then
      # shellcheck disable=SC2016
      run_json="$(gh api "repos/$repo/actions/runs/$wr_run_id" | jq -c --arg sha "$wr_head_sha" --arg repo "$repo" '
        select(.path == ".github/workflows/on-pull-request-review.yml"
          and .head_sha == $sha
          and .head_repository.full_name == $repo
          and (.event == "pull_request" or .event == "pull_request_target" or .event == "workflow_dispatch")
          and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main" and .ref == "refs/heads/main")) // {}')"
      [[ "$run_json" != "{}" && -n "$run_json" ]] || skip "workflow_run $wr_run_id failed trusted on-pull-request-review verification"
      wr_run_attempt="$(jq -r '.run_attempt // 1' <<<"$run_json")"
      wr_suite_id="$(jq -r '.check_suite_id // empty' <<<"$run_json")"
    fi
  fi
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
      isInMergeQueue
      mergeStateStatus
      headRefOid
      author { __typename login ... on User { databaseId } ... on Bot { databaseId } }
      headRepository { nameWithOwner }
      baseRepository { nameWithOwner }
      labels(first: 50) { pageInfo { hasNextPage } nodes { name } }
      files(first: 100) { pageInfo { hasNextPage } nodes { path } }
      reviewThreads(first: 100) {
        pageInfo { hasNextPage endCursor }
        nodes {
          isResolved
          comments(first: 1) {
            nodes {
              author { __typename ... on User { databaseId } ... on Bot { databaseId } }
            }
          }
        }
      }
      latestOpinionatedReviews(first: 100) {
        pageInfo { hasNextPage }
        nodes {
          state
          body
          commit { oid }
          author { __typename ... on User { databaseId } ... on Bot { databaseId } }
        }
      }
    }
  }
}'

gql="$(gh api graphql -F owner="$owner" -F repo="$name" -F "number=$pr_number" -f query="$query")"
# shellcheck disable=SC2016
readarray -t summary < <(jq -r --arg repo "$repo" --argjson aids "$trusted_actor_ids_json" --argjson fids "$trusted_feedback_ids_json" '
  .data.repository.pullRequest as $pr |
  if $pr == null then "MISSING"
  else (
    $pr.state // "",
    ($pr.isDraft | tostring),
    ($pr.isCrossRepository or (($pr.headRepository.nameWithOwner // "") != $repo) or (($pr.baseRepository.nameWithOwner // "") != $repo) | tostring),
    $pr.headRefOid // "",
    ((($pr.author.databaseId // 0) as $id | ($aids | index($id)) != null) | tostring),
    ($pr.labels.pageInfo.hasNextPage | tostring),
    ([$pr.labels.nodes[]?.name | ascii_downcase | select(. == "needs-human" or . == "needs-session" or . == "needs-owner-decision" or . == "security: outside-actor" or . == "do-not-merge" or . == "wip")] | length | tostring),
    ($pr.files.pageInfo.hasNextPage | tostring),
    ([($pr.reviewThreads.nodes // [])[] | select(.isResolved == false and ((.comments.nodes[0].author.databaseId // 0) as $id | ($fids | index($id)) != null))] | length | tostring),
    ($pr.reviewThreads.pageInfo.hasNextPage // false | tostring),
    ($pr.reviewThreads.pageInfo.endCursor // ""),
    ([($pr.latestOpinionatedReviews.nodes // [])[] | select(.state == "CHANGES_REQUESTED" and ((.commit.oid // "") == ($pr.headRefOid // "")) and ((.body // "" | gsub("^[[:space:]]+|[[:space:]]+$"; "") | length) > 0) and ((.author.databaseId // 0) as $id | ($fids | index($id)) != null))] | length | tostring),
    ($pr.latestOpinionatedReviews.pageInfo.hasNextPage // false | tostring),
    ($pr.isInMergeQueue // false | tostring),
    ($pr.mergeStateStatus // "")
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
changes_requested_count="${summary[11]:-0}"
reviews_has_next="${summary[12]:-false}"
is_in_merge_queue="${summary[13]:-false}"
merge_state_status="${summary[14]:-}"
protected_files="$(jq -c '.data.repository.pullRequest.files.nodes // []' <<<"$gql" |
  node "${BASH_SOURCE[0]%/*}/dependabot-policy.mjs" --check-protected |
  jq -r '.count // 1')"

[[ "$pr_state" == "OPEN" ]] || skip "PR #$pr_number state is $pr_state"
[[ "$is_fork" == "false" ]] || skip "PR #$pr_number is a fork"
[[ "$is_draft" == "false" ]] || skip "PR #$pr_number is draft"
[[ "$is_in_merge_queue" == "false" ]] || skip "PR #$pr_number is already in the merge queue"
[[ "$files_trunc" == "false" ]] || skip "PR #$pr_number changed files list truncated"
[[ "$protected_files" == "0" ]] || skip "PR #$pr_number touches protected workflow or automation files"
[[ "$trusted_author" == "true" ]] || skip "PR #$pr_number author is not trusted for auto-unblock"
[[ "$labels_trunc" == "false" ]] || skip "PR #$pr_number labels truncated"
[[ "$hold_count" == "0" ]] || skip "PR #$pr_number carries a hold label"

if [[ "$event" == "workflow_run" ]]; then
  [[ "$head_sha" == "$wr_head_sha" ]] || skip "workflow_run head $wr_head_sha is stale (PR head is $head_sha)"
  if [[ "$wr_run_path" == ".github/workflows/pr-require-checks.yml" && "$wr_conclusion" == "failure" && "$wr_run_id" =~ ^[1-9][0-9]*$ ]]; then
    if [[ "$merge_state_status" == "CLEAN" ]]; then
      paginate_unresolved_threads
      if [[ "$unresolved_count" == "0" && "$threads_has_next" == "false" && "$changes_requested_count" == "0" && "$reviews_has_next" == "false" ]]; then
        skip "PR #$pr_number is already CLEAN and mergeable with zero actionable review feedback"
      fi
    fi
    set +e
    prc_jobs="$(gh api "repos/$repo/actions/runs/$wr_run_id/jobs?per_page=100" 2>/dev/null)"
    prc_jobs_rc=$?
    set -e
    [[ "$prc_jobs_rc" -eq 0 && -n "$prc_jobs" ]] || prc_jobs='{}'
    # shellcheck disable=SC2016
    read -r only_ci_status has_passing_lane ci_attempt < <(jq -r '
      (.total_count // 999) as $total
      | (.jobs // []) as $jobs
      | [$jobs[] | select(.status != "completed" or (.conclusion != "success" and .conclusion != "skipped"))] as $failed
      | (($total <= 100 and ($failed | length) > 0 and all($failed[]; .name == "CI Status")) | tostring)
        + " "
        + (any($jobs[]; .name != "CI Status" and .conclusion == "success") | tostring)
        + " "
        + (([$jobs[] | select(.name == "CI Status") | (.run_attempt // 1)] | max // 1) | tostring)
    ' <<<"$prc_jobs")
    if [[ "$only_ci_status" == "true" ]]; then
      if [[ "$has_passing_lane" != "true" && "$ci_attempt" -gt 1 ]]; then
        set +e
        att1_jobs="$(gh api "repos/$repo/actions/runs/$wr_run_id/attempts/1/jobs?per_page=100" 2>/dev/null)"
        att1_jobs_rc=$?
        set -e
        if [[ "$att1_jobs_rc" -ne 0 || -z "$att1_jobs" ]]; then
          att1_class="ineligible"
        else
          # shellcheck disable=SC2016
          att1_class="$(jq -r '
            (.total_count // 999) as $total
            | (.jobs // []) as $jobs
            | any($jobs[]; .name != "CI Status" and .conclusion != "skipped") as $has_non_skipped_lane
            | if $total > 100 or ($jobs | length) == 0 then "ineligible"
              elif $has_non_skipped_lane then "full"
              else "contract-only" end
          ' <<<"$att1_jobs" 2>/dev/null || printf 'ineligible\n')"
        fi
        if [[ "$att1_class" == "contract-only" ]]; then
          skip "PR Require Checks contract-only run failed only on CI Status (no test lane ran)"
        fi
      elif [[ "$has_passing_lane" != "true" ]]; then
        skip "PR Require Checks contract-only run failed only on CI Status (no test lane ran)"
      fi
      check_review_pipeline_in_progress
      if [[ "$fp_active" == "true" ]]; then
        skip "PR Require Checks failed only on CI Status while Review Pull Request is still in progress"
      fi
      if [[ "$fp_latest_passed" == "true" && "$ci_attempt" -lt 2 ]]; then
        skip "PR Require Checks failed only on CI Status on attempt $ci_attempt after Review Pull Request already succeeded"
      fi
    fi
  fi
  if [[ "$wr_run_path" == ".github/workflows/on-review-signal.yml" ]]; then
    paginate_unresolved_threads
    if [[ "$unresolved_count" == "0" && "$threads_has_next" == "false" && "$changes_requested_count" == "0" && "$reviews_has_next" == "false" ]]; then
      skip "On Review Signal has zero actionable trusted review feedback"
    fi
    check_review_pipeline_in_progress
    if [[ "$fp_active" == "true" ]]; then
      skip "On Pull Request Review is still in progress for $head_sha"
    fi
  fi
  if [[ "$wr_run_path" == ".github/workflows/on-pull-request-review.yml" && "$wr_conclusion" == "success" ]]; then
    verdict_outcome="$(resolve_verdict_from_run --allow-noop-skipped "$repo" "$wr_run_id" "$wr_run_attempt" "$wr_suite_id" "$pr_number" "$wr_conclusion")"
    if [[ "$verdict_outcome" == "skipped" ]]; then
      skip "On Pull Request Review skipped Review Pull Request (no-op twin or exempt PR)"
    fi
    paginate_unresolved_threads
    if [[ "$unresolved_count" == "0" && "$threads_has_next" == "false" && "$changes_requested_count" == "0" && "$reviews_has_next" == "false" ]]; then
      if [[ "$verdict_outcome" == "pass" ]]; then
        skip "Review Pull Request passed cleanly with zero actionable trusted review feedback"
      fi
    fi
  fi
fi

emit proceed true
emit decision unblock
emit pr-number "$pr_number"
emit trigger-event "$trigger_event"
emit options-json "$(merge_unblock_options_json "$(jq -cn --arg te "$trigger_event" '{"trigger-event": $te}')")"
