#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=../../actions/log-api-budget/api-budget.bash
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token
# shellcheck source=./lib-verdict.sh
. "${BASH_SOURCE[0]%/*}/lib-verdict.sh"

SCRIPT_DIR="${BASH_SOURCE[0]%/*}"
DEPENDABOT_BOT_ID="49699333"       # magic-id: allow GitHub platform dependabot[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
MELODIC_RELEASE_BOT_ID="337859524" # magic-id: allow melodic-release[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
WEB_FLOW_BOT_ID="19864447"         # magic-id: allow GitHub platform web-flow committer user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

emit() {
  printf '%s=%s\n' "$1" "$2" >>"${GITHUB_OUTPUT:-/dev/null}"
}

skip() {
  local reason="$1"
  emit proceed false
  echo "Skipped auto-merge reconciliation: $reason"
  exit 0
}

classify_dependabot_pr() {
  local repo="$1" pr_number="$2" head_sha="$3" pr_json="$4"
  local commits_pages commits_json files_pages files_json
  commits_pages="$(gh api --paginate "repos/$repo/pulls/$pr_number/commits?per_page=100")"
  commits_json="$(jq -sc 'if all(.[]; type == "array") then add // [] else [] end' <<<"$commits_pages")"
  files_pages="$(gh api --paginate "repos/$repo/pulls/$pr_number/files?per_page=100")"
  files_json="$(jq -sc 'if all(.[]; type == "array") then add // [] else [] end' <<<"$files_pages")"
  local auto_cfg="${AUTOMATION_CONFIG_FILE:-.base/automation.json}"
  jq -cn \
    --arg repo "$repo" \
    --arg head_sha "$head_sha" \
    --arg policy_file "${STANDARDS_POLICY_FILE:-}" \
    --arg auto_cfg "$auto_cfg" \
    --argjson pr "$pr_json" \
    --argjson commits "$commits_json" \
    --argjson files "$files_json" \
    '{
      repository: $repo,
      pr: {
        authorLogin: ($pr.user.login // ""),
        authorId: ($pr.user.id // null),
        title: ($pr.title // ""),
        body: ($pr.body // ""),
        headSha: $head_sha,
        headRef: ($pr.head.ref // "")
      },
      commits: $commits,
      commitsTruncated: (($commits | length) != ($pr.commits // -1)),
      files: $files,
      filesTruncated: (($files | length) != ($pr.changed_files // -1)),
      policyFile: $policy_file,
      automationConfigFile: $auto_cfg
    }' | node "$SCRIPT_DIR/dependabot-policy.mjs"
}

review_switched_off() {
  local stage="$1" switch="$2"
  if [[ "$switch" == "true" || "${ANTHROPIC_PROVIDER_DISABLED:-}" == "true" ]]; then
    printf 'true\n'
    return 0
  fi
  jq -r --arg stage "$stage" '
    def on: if (.enabled | type) == "boolean" then .enabled elif .mode == null then null else .mode != "off" end;
    [.stages[$stage], .execution.stages[$stage] | on] | map(select(. != null)) | first == false
  ' "${AUTOMATION_CONFIG_FILE:-.base/automation.json}" 2>/dev/null || printf 'false\n'
}

list_missing_reviews() {
  local repo="$1" run_id="$2" jobs_json code_off security_off
  jobs_json="$(gh api --paginate "repos/$repo/actions/runs/$run_id/jobs?per_page=100")" || {
    printf 'unreadable job list\n'
    return 0
  }
  code_off="$(review_switched_off code-review "${PR_REVIEW_DISABLED:-}")"
  security_off="$(review_switched_off security-review "${SECURITY_REVIEW_DISABLED:-}")"
  jq -rs --argjson code_off "$code_off" --argjson security_off "$security_off" '
    [.[] | .jobs[] | select(.conclusion == "success") | .name] as $names
    | def ran($review): any($names[]; startswith("Review Pull Request / " + $review + " / ") and endswith(" / Run Agent"));
    [(if $code_off or ran("Review Code") then empty else "Review Code" end),
     (if $security_off or ran("Review Security") then empty else "Review Security" end)] | join(", ")
  ' <<<"$jobs_json" || printf 'unreadable job list\n'
}

# A review counts only when its run was created after the base branch last changed.
check_review_base() {
  local repo="$1" pr_number="$2" run_json="$3" timeline created
  timeline="$(gh api --paginate "repos/$repo/issues/$pr_number/timeline?per_page=100")" || {
    printf 'unreadable\n'
    return 0
  }
  created="$(jq -r '.created_at // ""' <<<"$run_json")"
  jq -rs --arg created "$created" '
    if all(.[]; length == 0) then error("no events") else . end
    | [.[][] | select(.event == "base_ref_changed" or .event == "automatic_base_change_succeeded") | .created_at | fromdateiso8601] as $changes
    | $changes == [] or ($created | fromdateiso8601) > ($changes | max)
    | if . then "current" else "earlier" end
  ' <<<"$timeline" 2>/dev/null || printf 'unreadable\n'
}

verify_release_bot_pr() {
  local repo="$1" pr_number="$2" head_sha="$3" pr_json="$4"
  local changed_files commits_pages commits_json files_pages files_json
  changed_files="$(jq -r '.changed_files // -1' <<<"$pr_json")"
  [[ "$changed_files" =~ ^[1-9][0-9]*$ ]] || {
    printf 'false\n'
    return 0
  }
  commits_pages="$(gh api --paginate "repos/$repo/pulls/$pr_number/commits?per_page=100")"
  commits_json="$(jq -sc 'if all(.[]; type == "array") then add // [] else [] end' <<<"$commits_pages")"
  files_pages="$(gh api --paginate "repos/$repo/pulls/$pr_number/files?per_page=100")"
  files_json="$(jq -sc 'if all(.[]; type == "array") then add // [] else [] end' <<<"$files_pages")"
  printf '%s\n' "$pr_json" "$commits_json" "$files_json" | jq -rs \
    --arg repo "$repo" \
    --arg sha "$head_sha" \
    --argjson bot_id "$MELODIC_RELEASE_BOT_ID" \
    --argjson web_flow_id "$WEB_FLOW_BOT_ID" \
    --argjson changed_files "$changed_files" \
    '
    if length != 3 then "false" else
    .[1] as $commits | .[2] as $files | .[0] |
    (
      (.user.login // "") == "melodic-release[bot]"
      and (.user.id // 0) == $bot_id
      and ((.head.ref // "") | startswith("release/"))
      and (.head.sha // "") == $sha
      and (.head.repo.full_name // "") == $repo
      and (.commits // -1) > 0
      and (($commits | length) == (.commits // -1))
      and (($commits | last | .sha // "") == $sha)
      and all($commits[];
        (.author.id // 0) == $bot_id
        and (.author.login // "") == "melodic-release[bot]"
        and ((.committer.id // 0) == $bot_id or (.committer.id // 0) == $web_flow_id)
        and (.commit.verification.verified // false) == true
        and (.commit.verification.reason // "") == "valid"
      )
      and ((.changed_files // -1) == $changed_files)
      and (($files | length) == $changed_files)
      and all($files[];
        ((.status == "modified") and (
          ((.filename // "") | test("^plugins/[^/]+/\\.claude-plugin/plugin\\.json$"))
          or ((.filename // "") | test("^(?:plugins|docs/contracts|docs/conventions)/[^/]+/CHANGELOG\\.md$"))
          or ((.filename // "") == ".claude-plugin/marketplace.json")
        ))
        or ((.status == "removed") and ((.filename // "") | test("^\\.changes/[^/]+/[^/]+\\.md$")))
      )
    ) | tostring
    end'
}

repo="${GITHUB_REPOSITORY:-}"
event="${EVENT_NAME:-}"
[[ "$repo" == */* ]] || {
  echo "::error::Missing GITHUB_REPOSITORY" >&2
  exit 1
}

pr_number=""
wr_run_id="${WR_RUN_ID:-}"
wr_run_path="${WR_RUN_PATH:-}"
wr_head_sha="${WR_HEAD_SHA:-}"
wr_suite_id=""
wr_conclusion=""

if [[ "$event" == "workflow_run" ]]; then
  case "$wr_run_path" in
    .github/workflows/on-pull-request-review.yml | .github/workflows/pr-require-checks.yml) ;;
    *) skip "unexpected workflow path $wr_run_path" ;;
  esac
  [[ "${WR_HEAD_REPO:-}" == "$repo" ]] || skip "fork or mismatched head repository"
  [[ "$wr_head_sha" =~ ^[0-9a-f]{40}$ ]] || skip "missing valid workflow_run head SHA"
  [[ "$wr_run_id" =~ ^[1-9][0-9]*$ ]] || skip "missing valid workflow_run id"
  case "${WR_CONCLUSION:-}" in
    skipped | cancelled | neutral) skip "workflow_run conclusion is ${WR_CONCLUSION:-}" ;;
    *) ;;
  esac
  if [[ "$wr_run_path" == ".github/workflows/pr-require-checks.yml" && "${WR_CONCLUSION:-}" != "success" && "${WR_CONCLUSION:-}" != "failure" ]]; then
    skip "PR Require Checks conclusion is ${WR_CONCLUSION:-}"
  fi
  if [[ "${WR_PR_NUMBER:-}" =~ ^[1-9][0-9]*$ ]]; then
    pr_number="$WR_PR_NUMBER"
  else
    pr_number="$(gh api "repos/$repo/commits/$wr_head_sha/pulls?per_page=10" |
      jq -r '[.[] | select(.state == "open")] | .[0].number // empty')"
    [[ "$pr_number" =~ ^[1-9][0-9]*$ ]] || skip "no open PR for $wr_head_sha"
  fi
elif [[ "$event" == "pull_request_target" || "$event" == "workflow_dispatch" ]]; then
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
  (((.head.repo.full_name // "") != $repo or (.base.repo.full_name // "") != $repo) | tostring),
  (.user.login // ""),
  (.user.id // 0 | tostring)
' --arg repo "$repo" <<<"$pr_json")
pr_state="${pr_fields[0]:-}"
head_sha="${pr_fields[1]:-}"
base_ref="${pr_fields[2]:-}"
is_draft="${pr_fields[3]:-true}"
is_fork="${pr_fields[4]:-true}"
pr_author="${pr_fields[5]:-}"
pr_author_id="${pr_fields[6]:-0}"

[[ "$pr_state" == "open" ]] || skip "PR #$pr_number is $pr_state"
[[ "$is_fork" == "false" ]] || skip "PR #$pr_number is from a fork"
[[ "$is_draft" == "false" ]] || skip "PR #$pr_number is draft"
[[ "$head_sha" =~ ^[0-9a-f]{40}$ ]] || skip "PR #$pr_number has invalid head SHA"

if [[ "$event" == "workflow_run" && "$head_sha" != "$wr_head_sha" ]]; then
  skip "workflow_run head $wr_head_sha is stale (PR head is $head_sha)"
fi

# shellcheck disable=SC2016
TRUSTED_FILTER='
  .path == ".github/workflows/on-pull-request-review.yml"
  and .head_sha == $sha
  and .head_repository.full_name == $repo
  and (.event == "pull_request" or .event == "pull_request_target" or .event == "workflow_dispatch")
  and .status == "completed"
  and .conclusion != "skipped"
  and (((.pull_requests // []) | length == 0) or any(.pull_requests // [] | .[]; .number == $pr))
  and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main" and .ref == "refs/heads/main")
'

find_trusted_pipeline_run() {
  local repo="$1" head_sha="$2" pr_number="$3"
  gh api --paginate "repos/$repo/actions/workflows/on-pull-request-review.yml/runs?head_sha=$head_sha&per_page=100" |
    jq -cs --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" \
      "[.[] | .workflow_runs // [] | .[] | select($TRUSTED_FILTER)] | sort_by(.id) | last // {}"
}

# shellcheck disable=SC2310 # the non-zero return IS the handled case
maybe_rerun_ci_status() {
  local target_repo="$1" target_run_id="$2" target_attempt="$3"
  local prc_jobs prc_jobs_rc only_ci_status rerun_rc
  [[ "$target_run_id" =~ ^[1-9][0-9]*$ && "$target_attempt" -lt 3 ]] || return 1
  prc_jobs_rc=0
  prc_jobs="$(gh api "repos/$target_repo/actions/runs/$target_run_id/attempts/$target_attempt/jobs?per_page=100" 2>/dev/null)" || prc_jobs_rc=$?
  [[ "$prc_jobs_rc" -eq 0 && -n "$prc_jobs" ]] || prc_jobs='{}'
  # shellcheck disable=SC2016
  only_ci_status="$(jq -r '
    (.total_count // 999) as $total
    | (.jobs // []) as $jobs
    | [$jobs[] | select(.status != "completed" or (.conclusion != "success" and .conclusion != "skipped"))] as $failed
    | ($total <= 100 and ($failed | length) > 0 and all($failed[]; .name == "CI Status"))
  ' <<<"$prc_jobs")" || return 1
  [[ "$only_ci_status" == "true" ]] || return 1
  rerun_rc=0
  gh api -X POST "repos/$target_repo/actions/runs/$target_run_id/rerun-failed-jobs" >/dev/null 2>&1 || rerun_rc=$?
  if [[ "$rerun_rc" -eq 0 ]]; then
    echo "Triggered rerun-failed-jobs on PR Require Checks run $target_run_id (attempt $target_attempt) after Review Pull Request passed."
    return 0
  fi
  echo "::warning::Could not trigger rerun-failed-jobs on PR Require Checks run $target_run_id."
  return 1
}

if [[ "$event" == "pull_request_target" ]]; then
  if [[ "$pr_author" == "dependabot[bot]" && "$pr_author_id" == "$DEPENDABOT_BOT_ID" ]]; then
    tier_json="$(classify_dependabot_pr "$repo" "$pr_number" "$head_sha" "$pr_json")"
    tier="$(jq -r '.tier // "review"' <<<"$tier_json")"
    reasons="$(jq -r '(.reasons // []) | join(",")' <<<"$tier_json")"
    if [[ "$tier" != "auto" ]]; then
      run_json="$(find_trusted_pipeline_run "$repo" "$head_sha" "$pr_number")"
      fp_run_id="$(jq -r '.id // empty' <<<"$run_json")"
      fp_run_attempt="$(jq -r '.run_attempt // 1' <<<"$run_json")"
      fp_suite_id="$(jq -r '.check_suite_id // empty' <<<"$run_json")"
      fp_conclusion="$(jq -r '.conclusion // empty' <<<"$run_json")"
      fp_outcome="missing"
      if [[ -n "$fp_run_id" ]]; then
        fp_outcome="$(resolve_verdict_from_run "$repo" "$fp_run_id" "$fp_run_attempt" "$fp_suite_id" "$pr_number" "$fp_conclusion")"
      fi
      if [[ "$fp_outcome" != "pass" ]]; then
        skip "Dependabot PR #$pr_number is review-tier (${reasons:-policy}); awaiting Review Pull Request verdict"
      fi
      review_base="$(check_review_base "$repo" "$pr_number" "$run_json")"
      [[ "$review_base" == "current" ]] || skip "Dependabot PR #$pr_number is review-tier (${reasons:-policy}); awaiting a review of the current base branch (run $fp_run_id: $review_base)"
      missing_reviews="$(list_missing_reviews "$repo" "$fp_run_id")"
      [[ -z "$missing_reviews" ]] || skip "Dependabot PR #$pr_number is review-tier (${reasons:-policy}); reviews not confirmed in run $fp_run_id: $missing_reviews"
    fi
  elif [[ "$pr_author" == "melodic-release[bot]" && "$pr_author_id" == "$MELODIC_RELEASE_BOT_ID" ]]; then
    release_verified="$(verify_release_bot_pr "$repo" "$pr_number" "$head_sha" "$pr_json")"
    if [[ "$release_verified" != "true" ]]; then
      skip "melodic-release[bot] PR #$pr_number failed release-branch provenance verification"
    fi
  else
    skip "pull_request_target merge trigger applies only to verified dependabot[bot] or melodic-release[bot] PRs"
  fi
  emit proceed true
  emit pr-number "$pr_number"
  emit head-sha "$head_sha"
  emit base-ref "$base_ref"
  emit pipeline-outcome pass
  emit verify-hold false
  emit is-fork "$is_fork"
  emit is-draft "$is_draft"
  exit 0
fi

if [[ "$event" == "workflow_run" && "$wr_run_path" == ".github/workflows/pr-require-checks.yml" && "${WR_CONCLUSION:-}" == "failure" ]]; then
  # shellcheck disable=SC2016
  CHECKS_FAIL_FILTER='
    .path == ".github/workflows/pr-require-checks.yml"
    and .head_sha == $sha
    and .head_repository.full_name == $repo
    and .event == "pull_request"
    and .status == "completed"
    and .conclusion == "failure"
    and any(.pull_requests // [] | .[]; .number == $pr)
  '
  checks_run="$(gh api "repos/$repo/actions/runs/$wr_run_id" |
    jq -c --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" "select($CHECKS_FAIL_FILTER) // {}")"
  [[ "$checks_run" != "{}" && -n "$checks_run" ]] || skip "workflow_run $wr_run_id failed trusted failed pr-require-checks verification"
  prc_attempt="$(jq -r '.run_attempt // 1' <<<"$checks_run")"
  if [[ "$prc_attempt" -lt 3 ]]; then
    run_json="$(find_trusted_pipeline_run "$repo" "$head_sha" "$pr_number")"
    fp_run_id="$(jq -r '.id // empty' <<<"$run_json")"
    fp_run_attempt="$(jq -r '.run_attempt // 1' <<<"$run_json")"
    fp_suite_id="$(jq -r '.check_suite_id // empty' <<<"$run_json")"
    fp_conclusion="$(jq -r '.conclusion // empty' <<<"$run_json")"
    if [[ -n "$fp_run_id" ]]; then
      fp_outcome="$(resolve_verdict_from_run "$repo" "$fp_run_id" "$fp_run_attempt" "$fp_suite_id" "$pr_number" "$fp_conclusion")"
      if [[ "$fp_outcome" == "pass" ]]; then
        review_base="$(check_review_base "$repo" "$pr_number" "$run_json")"
        # shellcheck disable=SC2310 # a rerun that did not start never changes the merge decision
        [[ "$review_base" != "current" ]] || maybe_rerun_ci_status "$repo" "$wr_run_id" "$prc_attempt" || true
      fi
    fi
  fi
  skip "PR Require Checks failed; reconciled CI Status rerun eligibility and awaiting green CI Status"
fi

if [[ "$event" == "workflow_run" && "$wr_run_path" == ".github/workflows/pr-require-checks.yml" ]]; then
  if [[ "$pr_author" != "dependabot[bot]" || "$pr_author_id" != "$DEPENDABOT_BOT_ID" ]]; then
    skip "PR Require Checks merge trigger applies only to verified dependabot[bot] auto-tier PRs"
  fi
  # shellcheck disable=SC2016
  CHECKS_RUN_FILTER='
    .path == ".github/workflows/pr-require-checks.yml"
    and .head_sha == $sha
    and .head_repository.full_name == $repo
    and .event == "pull_request"
    and .status == "completed"
    and .conclusion == "success"
    and any(.pull_requests // [] | .[]; .number == $pr)
  '
  checks_run="$(gh api "repos/$repo/actions/runs/$wr_run_id" |
    jq -c --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" "select($CHECKS_RUN_FILTER) // {}")"
  [[ "$checks_run" != "{}" && -n "$checks_run" ]] || skip "workflow_run $wr_run_id failed trusted pr-require-checks verification"

  tier_json="$(classify_dependabot_pr "$repo" "$pr_number" "$head_sha" "$pr_json")"
  tier="$(jq -r '.tier // "review"' <<<"$tier_json")"
  reasons="$(jq -r '(.reasons // []) | join(",")' <<<"$tier_json")"
  if [[ "$tier" != "auto" ]]; then
    run_json="$(find_trusted_pipeline_run "$repo" "$head_sha" "$pr_number")"
    fp_run_id="$(jq -r '.id // empty' <<<"$run_json")"
    fp_run_attempt="$(jq -r '.run_attempt // 1' <<<"$run_json")"
    fp_suite_id="$(jq -r '.check_suite_id // empty' <<<"$run_json")"
    fp_conclusion="$(jq -r '.conclusion // empty' <<<"$run_json")"
    fp_outcome="missing"
    if [[ -n "$fp_run_id" ]]; then
      fp_outcome="$(resolve_verdict_from_run "$repo" "$fp_run_id" "$fp_run_attempt" "$fp_suite_id" "$pr_number" "$fp_conclusion")"
    fi
    if [[ "$fp_outcome" != "pass" ]]; then
      skip "Dependabot PR #$pr_number is review-tier (${reasons:-policy}); awaiting Review Pull Request verdict"
    fi
    review_base="$(check_review_base "$repo" "$pr_number" "$run_json")"
    [[ "$review_base" == "current" ]] || skip "Dependabot PR #$pr_number is review-tier (${reasons:-policy}); awaiting a review of the current base branch (run $fp_run_id: $review_base)"
    missing_reviews="$(list_missing_reviews "$repo" "$fp_run_id")"
    [[ -z "$missing_reviews" ]] || skip "Dependabot PR #$pr_number is review-tier (${reasons:-policy}); reviews not confirmed in run $fp_run_id: $missing_reviews"
  fi
  emit proceed true
  emit pr-number "$pr_number"
  emit head-sha "$head_sha"
  emit base-ref "$base_ref"
  emit pipeline-outcome pass
  emit verify-hold false
  emit is-fork "$is_fork"
  emit is-draft "$is_draft"
  exit 0
fi

wr_run_attempt="1"
if [[ "$event" == "workflow_run" ]]; then
  run_json="$(gh api "repos/$repo/actions/runs/$wr_run_id" |
    jq -c --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" "select($TRUSTED_FILTER) // {}")"
  [[ "$run_json" != "{}" && -n "$run_json" ]] || skip "workflow_run $wr_run_id failed trusted on-pull-request-review verification"
  wr_run_attempt="$(jq -r '.run_attempt // 1' <<<"$run_json")"
  wr_suite_id="$(jq -r '.check_suite_id // empty' <<<"$run_json")"
  wr_conclusion="$(jq -r '.conclusion // empty' <<<"$run_json")"
else
  run_json="$(find_trusted_pipeline_run "$repo" "$head_sha" "$pr_number")"
  wr_run_id="$(jq -r '.id // empty' <<<"$run_json")"
  wr_run_attempt="$(jq -r '.run_attempt // 1' <<<"$run_json")"
  wr_suite_id="$(jq -r '.check_suite_id // empty' <<<"$run_json")"
  wr_conclusion="$(jq -r '.conclusion // empty' <<<"$run_json")"
fi

if [[ "$event" == "workflow_dispatch" && -z "$wr_run_id" && "$pr_author" == "dependabot[bot]" && "$pr_author_id" == "$DEPENDABOT_BOT_ID" ]]; then
  tier_json="$(classify_dependabot_pr "$repo" "$pr_number" "$head_sha" "$pr_json")"
  tier="$(jq -r '.tier // "review"' <<<"$tier_json")"
  if [[ "$tier" == "auto" ]]; then
    ci_conclusion="$(gh api "repos/$repo/commits/$head_sha/check-runs?check_name=CI%20Status&filter=latest&per_page=20" |
      jq -r '[.check_runs // [] | .[] | select(.app.slug == "github-actions" and .status == "completed")] | sort_by(.id) | last | .conclusion // "missing"')"
    if [[ "$ci_conclusion" == "success" ]]; then
      pipeline_outcome="pass"
    else
      pipeline_outcome="hold"
    fi
  else
    pipeline_outcome="fail"
  fi
else
  pipeline_outcome="$(resolve_verdict_from_run "$repo" "$wr_run_id" "$wr_run_attempt" "$wr_suite_id" "$pr_number" "$wr_conclusion")"
  tier="review"
  if [[ "$pipeline_outcome" == "pass" && "$pr_author" == "dependabot[bot]" && "$pr_author_id" == "$DEPENDABOT_BOT_ID" ]]; then
    tier_json="$(classify_dependabot_pr "$repo" "$pr_number" "$head_sha" "$pr_json")"
    tier="$(jq -r '.tier // "review"' <<<"$tier_json")"
    if [[ "$tier" != "auto" ]]; then
      reasons="$(jq -r '(.reasons // []) | join(",")' <<<"$tier_json")"
      missing_reviews="$(list_missing_reviews "$repo" "$wr_run_id")"
      only_unreadable="$(jq -r '(.reasons // []) | length > 0 and all(.[]; startswith("policy-unreadable:") or startswith("automation-config-unreadable:"))' <<<"$tier_json")"
      # A hold takes a queued pull request out of the queue, so a policy or job list that can't be read only skips.
      if [[ "$missing_reviews" == unreadable* || (-n "$missing_reviews" && "$only_unreadable" == "true") ]]; then
        skip "Dependabot PR #$pr_number could not be checked (${reasons:-policy}); reviews not confirmed in run $wr_run_id: $missing_reviews"
      fi
      if [[ -n "$missing_reviews" ]]; then
        echo "Dependabot PR #$pr_number is review-tier (${reasons:-policy}); reviews not confirmed in run $wr_run_id: $missing_reviews"
        pipeline_outcome="hold"
      fi
    fi
  fi
  release_verified="false"
  if [[ "$pipeline_outcome" == "pass" && "$pr_author" == "melodic-release[bot]" && "$pr_author_id" == "$MELODIC_RELEASE_BOT_ID" ]]; then
    release_verified="$(verify_release_bot_pr "$repo" "$pr_number" "$head_sha" "$pr_json")"
  fi
  # CI Status asks neither of these for a review, so neither needs one of the current base.
  if [[ "$pipeline_outcome" == "pass" && "$tier" != "auto" && "$release_verified" != "true" ]]; then
    review_base="$(check_review_base "$repo" "$pr_number" "$run_json")"
    [[ "$review_base" != "unreadable" ]] || skip "could not read when PR #$pr_number's base branch last changed"
    if [[ "$review_base" != "current" ]]; then
      echo "PR #$pr_number awaits a review of its current base branch; run $wr_run_id started before the base branch last changed"
      pipeline_outcome="hold"
    fi
  fi
fi

verify_hold="true"
if [[ "$pipeline_outcome" == "pass" ]]; then
  verify_hold="false"
  if [[ "$event" == "workflow_run" && "$wr_run_path" == ".github/workflows/on-pull-request-review.yml" ]]; then
    # shellcheck disable=SC2016
    prc_run="$(gh api "repos/$repo/actions/workflows/pr-require-checks.yml/runs?head_sha=$head_sha&event=pull_request&per_page=10" |
      jq -c --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" '
        [.workflow_runs // [] | .[] | select(
          .path == ".github/workflows/pr-require-checks.yml"
          and .head_sha == $sha
          and .head_repository.full_name == $repo
          and any(.pull_requests // [] | .[]; .number == $pr)
        )] | sort_by(.id) | last // {}')"
    prc_run_id="$(jq -r '.id // empty' <<<"$prc_run")"
    prc_status="$(jq -r '.status // ""' <<<"$prc_run")"
    prc_conclusion="$(jq -r '.conclusion // ""' <<<"$prc_run")"
    prc_attempt="$(jq -r '.run_attempt // 1' <<<"$prc_run")"
    if [[ "$prc_run_id" =~ ^[1-9][0-9]*$ && "$prc_status" == "completed" && "$prc_conclusion" == "failure" && "$prc_attempt" -lt 3 ]]; then
      # shellcheck disable=SC2310 # a rerun that did not start never changes the merge decision
      maybe_rerun_ci_status "$repo" "$prc_run_id" "$prc_attempt" || true
    fi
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
