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
  echo "Skipped auto-merge reconciliation: $reason"
  exit 0
}

repo="${GITHUB_REPOSITORY:-}"
event="${EVENT_NAME:-}"
[[ "$repo" == */* ]] || {
  echo "::error::Missing GITHUB_REPOSITORY" >&2
  exit 1
}

pr_number=""
wr_run_id="${WR_RUN_ID:-}"
wr_head_sha="${WR_HEAD_SHA:-}"
wr_suite_id=""
wr_conclusion=""

if [[ "$event" == "workflow_run" ]]; then
  [[ "${WR_RUN_PATH:-}" == ".github/workflows/factory-pr-pipeline.yml" ]] || skip "unexpected workflow path ${WR_RUN_PATH:-}"
  [[ "${WR_HEAD_REPO:-}" == "$repo" ]] || skip "fork or mismatched head repository"
  [[ "$wr_head_sha" =~ ^[0-9a-f]{40}$ ]] || skip "missing valid workflow_run head SHA"
  [[ "$wr_run_id" =~ ^[1-9][0-9]*$ ]] || skip "missing valid workflow_run id"
  case "${WR_CONCLUSION:-}" in
    skipped | cancelled | neutral) skip "workflow_run conclusion is ${WR_CONCLUSION:-}" ;;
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

pr_json="$(gh api "repos/$repo/pulls/$pr_number")"
readarray -t pr_fields < <(jq -r '
  .state // "",
  .head.sha // "",
  .base.ref // "",
  (.draft // false | tostring),
  (((.head.repo.full_name // "") != $repo or (.base.repo.full_name // "") != $repo) | tostring)
' --arg repo "$repo" <<<"$pr_json")
pr_state="${pr_fields[0]:-}"
head_sha="${pr_fields[1]:-}"
base_ref="${pr_fields[2]:-}"
is_draft="${pr_fields[3]:-true}"
is_fork="${pr_fields[4]:-true}"

[[ "$pr_state" == "open" ]] || skip "PR #$pr_number is $pr_state"
[[ "$is_fork" == "false" ]] || skip "PR #$pr_number is from a fork"
[[ "$is_draft" == "false" ]] || skip "PR #$pr_number is draft"
[[ "$head_sha" =~ ^[0-9a-f]{40}$ ]] || skip "PR #$pr_number has invalid head SHA"

if [[ "$event" == "workflow_run" && "$head_sha" != "$wr_head_sha" ]]; then
  skip "workflow_run head $wr_head_sha is stale (PR head is $head_sha)"
fi

# shellcheck disable=SC2016
TRUSTED_FILTER='
  .path == ".github/workflows/factory-pr-pipeline.yml"
  and .head_sha == $sha
  and .head_repository.full_name == $repo
  and (.event == "pull_request" or .event == "pull_request_target")
  and .status == "completed"
  and any(.pull_requests // [] | .[]; .number == $pr)
  and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/factory-pr-pipeline.yml@main" and .ref == "refs/heads/main")
'

if [[ "$event" == "workflow_run" ]]; then
  run_json="$(gh api "repos/$repo/actions/runs/$wr_run_id" |
    jq -c --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" "select($TRUSTED_FILTER) // {}")"
  [[ "$run_json" != "{}" && -n "$run_json" ]] || skip "workflow_run $wr_run_id failed trusted factory-pr-pipeline verification"
  wr_suite_id="$(jq -r '.check_suite_id // empty' <<<"$run_json")"
  wr_conclusion="$(jq -r '.conclusion // empty' <<<"$run_json")"
else
  run_json="$(gh api "repos/$repo/actions/workflows/factory-pr-pipeline.yml/runs?head_sha=$head_sha&per_page=20" |
    jq -c --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" \
      "[.workflow_runs // [] | .[] | select($TRUSTED_FILTER)] | sort_by(.id) | last // {}")"
  wr_suite_id="$(jq -r '.check_suite_id // empty' <<<"$run_json")"
  wr_conclusion="$(jq -r '.conclusion // empty' <<<"$run_json")"
fi

verdict_conclusion="missing"
if [[ "$wr_suite_id" =~ ^[1-9][0-9]*$ ]]; then
  checks_json="$(gh api "repos/$repo/check-suites/$wr_suite_id/check-runs?check_name=PR%20Pipeline%20%2F%20Publish%20Pipeline%20Verdict&per_page=20")"
  verdict_conclusion="$(jq -r '[.check_runs // [] | .[] | select(.app.slug == "github-actions" and .status == "completed")] | sort_by(.id) | last | .conclusion // "missing"' <<<"$checks_json")"
fi

comments_json="$(gh api --paginate "repos/$repo/issues/$pr_number/comments?per_page=100")"
comment_body="$(jq -rs '
  [ .[] | .[]? | select(.user.login == "github-actions[bot]" and ((.body // "") | contains("<!-- factory-pr-pipeline-verdict -->"))) ]
  | last | .body // ""' <<<"$comments_json")"

head_short="${head_sha:0:7}"
comment_outcome=""
comment_sha=""
if [[ "$comment_body" =~ Factory[[:space:]]PR[[:space:]]Pipeline[[:space:]]—[[:space:]]\`(pass|hold|fail)\`[[:space:]]\(\`([0-9a-f]{7})\`\) ]]; then
  comment_outcome="${BASH_REMATCH[1]}"
  comment_sha="${BASH_REMATCH[2]}"
fi

pipeline_outcome="fail"
verify_hold="true"
if [[ "$wr_conclusion" == "success" && "$verdict_conclusion" == "success" ]]; then
  if [[ -n "$comment_body" ]]; then
    if [[ "$comment_sha" != "$head_short" ]]; then
      pipeline_outcome="hold"
      verify_hold="true"
    elif [[ "$comment_outcome" == "fail" ]]; then
      pipeline_outcome="fail"
      verify_hold="true"
    elif [[ "$comment_outcome" == "hold" || "$comment_body" == *"**Hold reasons:**"* ]]; then
      pipeline_outcome="hold"
      verify_hold="true"
    elif [[ "$comment_outcome" == "pass" ]]; then
      pipeline_outcome="pass"
      verify_hold="false"
    fi
  else
    pipeline_outcome="hold"
    verify_hold="true"
  fi
fi

emit proceed true
emit pr-number "$pr_number"
emit head-sha "$head_sha"
emit base-ref "$base_ref"
emit pipeline-outcome "$pipeline_outcome"
emit verify-hold "$verify_hold"
emit is-fork "$is_fork"
emit is-draft "$is_draft"
