#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=../../actions/log-api-budget/api-budget.bash
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token
# shellcheck source=./lib-verdict.sh
. "${BASH_SOURCE[0]%/*}/lib-verdict.sh"

resolve_merge_verdict() {
  resolve_verdict_from_run --allow-noop-skipped "$1" "$2" "$3" "$4" "$5" "$6" "$base_ref"
}

SCRIPT_DIR="${BASH_SOURCE[0]%/*}"
DEPENDABOT_BOT_ID="49699333" # magic-id: allow GitHub platform dependabot[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

load_self_merging_app_ids() {
  local pipeline_file="${PIPELINE_CONFIG_FILE:-}"
  self_merging_app_ids_json="[]"
  if [[ -z "$pipeline_file" || ! -r "$pipeline_file" ]]; then
    return 0
  fi
  local raw_ids
  raw_ids="$(awk '
    /^adoption:[[:space:]]*$/ { in_ad = 1; in_list = 0; next }
    in_ad && /^[^[:space:]#]/ { in_ad = 0; in_list = 0 }
    in_ad && /^[[:space:]]+self-merging-apps:[[:space:]]*\[/ {
      sub(/^[^[]*\[/, "")
      sub(/\].*$/, "")
      print
      exit
    }
    in_ad && /^[[:space:]]+self-merging-apps:[[:space:]]*(#.*)?$/ {
      in_list = 1
      next
    }
    in_list && /^[[:space:]]*-[[:space:]]*/ {
      line = $0
      sub(/^[[:space:]]*-[[:space:]]*/, "", line)
      sub(/[[:space:]]*#.*$/, "", line)
      print line
      next
    }
    in_list && !/^[[:space:]]*(#.*)?$/ { in_list = 0 }
  ' "$pipeline_file")"
  if [[ -n "$raw_ids" ]]; then
    self_merging_app_ids_json="$(printf '%s\n' "$raw_ids" | tr ', ' '\n' | awk '/^[1-9][0-9]*$/' | jq -s -c 'unique')"
  fi
}

emit() {
  printf '%s=%s\n' "$1" "$2" >>"${GITHUB_OUTPUT:-/dev/null}"
}

load_hold_labels_json() {
  local labels_file="${MERGE_HOLD_LABELS_FILE:-}"
  local builtin_json='["do-not-merge","pr-verify-failed","security: outside-actor","needs-human","needs-session","needs-owner-decision","needs-issue-linkage","wip"]'
  if [[ -z "$labels_file" ]]; then
    local cfg_path="${AUTOMATION_CONFIG_FILE:-.base/automation.json}"
    local cfg_dir="${cfg_path%/*}"
    if [[ "$cfg_dir" != "$cfg_path" && -r "$cfg_dir/lib/merge-hold-labels.json" ]]; then
      labels_file="$cfg_dir/lib/merge-hold-labels.json"
    elif [[ -r ".base/lib/merge-hold-labels.json" ]]; then
      labels_file=".base/lib/merge-hold-labels.json"
    fi
  fi
  if [[ -n "$labels_file" && -r "$labels_file" ]]; then
    jq -cn --argjson builtin "$builtin_json" --slurpfile extra "$labels_file" '
      ($builtin + (if ($extra[0] | type) == "array" then [$extra[0][] | select(type == "string")] else [] end))
      | map(ascii_downcase) | unique
    ' 2>/dev/null || printf '%s\n' "$builtin_json"
  else
    printf '%s\n' "$builtin_json"
  fi
}

verdict_has_explicit_failure() {
  local repo="$1" run_id="$2" run_attempt="$3" pr_number="$4" telemetry_jsonl="" explicit="false"
  [[ "$run_id" =~ ^[1-9][0-9]*$ && "$run_attempt" =~ ^[1-9][0-9]*$ ]] || return 1
  # shellcheck disable=SC2311 # empty telemetry means no explicit failure verdict
  telemetry_jsonl="$(verdict_telemetry "$repo" "$run_id" "$run_attempt" "$pr_number")"
  [[ -n "$telemetry_jsonl" ]] || return 1
  # shellcheck disable=SC2016
  explicit="$(jq -rs \
    --arg run_id "$run_id" \
    --arg attempt "$run_attempt" \
    --arg pr "$pr_number" \
    --arg repo "$repo" '
    (any(.[];
      .schemaVersion == 1
      and .stage == "review"
      and (.repository // "") == $repo
      and (.workItemRef == null or ((.workItemRef.id // "") | tostring) == $pr)
      and ((.runRef.id // "") | tostring) == $run_id
      and ((.runRef.attempt // "") | tostring) == $attempt
      and .dispatchMetadata.capability == "pull-request-review"
      and .dispatchMetadata.entityKind == "pr"
      and ((.dispatchMetadata.entityId // "") | tostring) == $pr
      and ((.dispatchMetadata.runId // "") | tostring) == $run_id
      and ((.dispatchMetadata.runAttempt // "") | tostring) == $attempt
      and (.eventType == "stage.failed" or .status == "failed" or .dispatchMetadata.outcome == "failure" or .dispatchMetadata.outcome == "hold"))
    or any(.[];
      (.resourceSpans[0].scopeSpans[0].spans[0].attributes // []) as $attrs
      | (($attrs[] | select(.key == "automation.stage") | .value.stringValue) == "review")
      and (($attrs[] | select(.key == "automation.capability") | .value.stringValue) == "pull-request-review")
      and (($attrs[] | select(.key == "cicd.pipeline.run.id") | .value.stringValue) == $run_id)
      and ([$attrs[] | select(.key == "automation.entity.kind") | .value.stringValue] as $ekinds
        | ($ekinds | length) == 0 or (($ekinds | length) == 1 and $ekinds[0] == "pr"))
      and ([$attrs[] | select(.key == "automation.entity.id") | .value.stringValue] as $eids
        | ($eids | length) == 0 or (($eids | length) == 1 and $eids[0] == $pr))
      and ([$attrs[] | select(.key == "automation.repository") | .value.stringValue] as $erepos
        | ($erepos | length) == 0 or (($erepos | length) == 1 and $erepos[0] == $repo))
      and ((($attrs[] | select(.key == "automation.status") | .value.stringValue) | . == "fail" or . == "hold")
        or ((.resourceSpans[0].scopeSpans[0].spans[0].status.code // 0) == 2))))
    | tostring' <<<"$telemetry_jsonl" 2>/dev/null || printf 'false\n')"
  [[ "$explicit" == "true" ]]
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
  local repo="$1" run_id="$2" jobs_json code_off security_off jobs_rc=0
  set +e
  jobs_json="$(gh api --paginate "repos/$repo/actions/runs/$run_id/jobs?per_page=100")"
  jobs_rc=$?
  set -e
  if [[ "$jobs_rc" -ne 0 ]]; then
    printf 'unreadable job list\n'
    return 0
  fi
  code_off="$(review_switched_off code-review "${PR_REVIEW_DISABLED:-}")"
  security_off="$(review_switched_off security-review "${SECURITY_REVIEW_DISABLED:-}")"
  jq -rs --argjson code_off "$code_off" --argjson security_off "$security_off" '
    [.[] | .jobs[] | select(.conclusion == "success") | .name] as $names
    | def ran($review): any($names[]; startswith("Review Pull Request / " + $review + " / ") and endswith(" / Run Agent"));
    [(if $code_off or ran("Review Code") then empty else "Review Code" end),
     (if $security_off or ran("Review Security") then empty else "Review Security" end)] | join(", ")
  ' <<<"$jobs_json" || printf 'unreadable job list\n'
}

resolve_dispatch_review_run() {
  local raw_run="" raw_rc=0 run_event="" run_json="" artifacts_rc=0 extracted_pr=""
  set +e
  raw_run="$(gh api "repos/$repo/actions/runs/$wr_run_id" 2>/dev/null)"
  raw_rc=$?
  set -e
  [[ "$raw_rc" -eq 0 && -n "$raw_run" ]] || return 0
  run_event="$(jq -r '.event // ""' <<<"$raw_run" 2>/dev/null || true)"
  [[ "$run_event" == "workflow_dispatch" ]] || return 0
  run_json="$(dispatch_filter_trusted_run "$raw_run" "$wr_head_sha" "$repo")"
  [[ "$run_json" != "{}" && -n "$run_json" ]] || skip "workflow_dispatch review run $wr_run_id failed trusted main verification"
  # shellcheck disable=SC2310 # non-zero return triggers fail-closed skip
  dispatch_verify_actor "$run_json" || skip "workflow_dispatch review run $wr_run_id triggered by untrusted actor"
  wr_run_attempt="$(jq -r '.run_attempt // empty' <<<"$run_json")"
  wr_suite_id="$(jq -r '.check_suite_id // empty' <<<"$run_json")"
  wr_conclusion="$(jq -r '.conclusion // empty' <<<"$run_json")"
  [[ "$wr_run_attempt" =~ ^[1-9][0-9]*$ && "$wr_suite_id" =~ ^[1-9][0-9]*$ ]] || skip "workflow_dispatch review run $wr_run_id missing valid attempt or check_suite_id"
  set +e
  dispatch_artifacts_json="$(gh api --paginate "repos/$repo/actions/runs/$wr_run_id/artifacts?per_page=100" 2>/dev/null)"
  artifacts_rc=$?
  set -e
  [[ "$artifacts_rc" -eq 0 && -n "$dispatch_artifacts_json" ]] || skip "workflow_dispatch review run $wr_run_id artifacts unreadable"
  # shellcheck disable=SC2310 # non-zero return triggers fail-closed skip
  extracted_pr="$(dispatch_extract_unique_review_pr "$wr_run_id" "$wr_run_attempt" "$dispatch_artifacts_json")" || skip "workflow_dispatch review run $wr_run_id has no unique review telemetry artifact"
  pr_number="$extracted_pr"
  dispatch_review_run="true"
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
wr_run_attempt="1"
wr_suite_id=""
wr_conclusion=""
dispatch_review_run="false"
dispatch_artifacts_json=""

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
    if [[ ! "$pr_number" =~ ^[1-9][0-9]*$ && "$wr_run_path" == ".github/workflows/on-pull-request-review.yml" ]]; then
      resolve_dispatch_review_run
    fi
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

hold_labels_json="$(load_hold_labels_json)"
pr_json="$(gh api "repos/$repo/pulls/$pr_number")"
# shellcheck disable=SC2016
readarray -t pr_fields < <(jq -r '
  .state // "",
  .head.sha // "",
  .base.ref // "",
  (.draft // false | tostring),
  (((.head.repo.full_name // "") != $repo or (.base.repo.full_name // "") != $repo) | tostring),
  (.user.login // ""),
  (.user.id // 0 | tostring),
  (.auto_merge != null | tostring),
  (any(.labels // [] | .[]; ((.name // "") | ascii_downcase) as $n | any($holds[]; . == $n)) | tostring)
' --arg repo "$repo" --argjson holds "$hold_labels_json" <<<"$pr_json")
pr_state="${pr_fields[0]:-}"
head_sha="${pr_fields[1]:-}"
base_ref="${pr_fields[2]:-}"
is_draft="${pr_fields[3]:-true}"
is_fork="${pr_fields[4]:-true}"
pr_author="${pr_fields[5]:-}"
pr_author_id="${pr_fields[6]:-0}"
auto_merge_armed="${pr_fields[7]:-false}"
has_hold_label="${pr_fields[8]:-false}"

[[ "$pr_state" == "open" ]] || skip "PR #$pr_number is $pr_state"
[[ "$is_fork" == "false" ]] || skip "PR #$pr_number is from a fork"
[[ "$is_draft" == "false" ]] || skip "PR #$pr_number is draft"
[[ "$head_sha" =~ ^[0-9a-f]{40}$ ]] || skip "PR #$pr_number has invalid head SHA"

self_merging_app_ids_json="[]"
load_self_merging_app_ids
if [[ "$event" != "workflow_dispatch" && "$pr_author_id" =~ ^[1-9][0-9]*$ ]]; then
  # shellcheck disable=SC2016
  is_self_merging="$(jq -rn --argjson id "$pr_author_id" --argjson apps "$self_merging_app_ids_json" '($apps | index($id)) != null')"
  if [[ "$is_self_merging" == "true" ]]; then
    skip "PR #$pr_number author id $pr_author_id is a self-merging app (adoption.self-merging-apps)"
  fi
fi

if [[ "$event" == "workflow_run" ]]; then
  if [[ "$dispatch_review_run" == "true" ]]; then
    # shellcheck disable=SC2310 # non-zero return triggers fail-closed skip
    dispatch_verify_trigger_check "$repo" "$wr_suite_id" || skip "workflow_dispatch review run $wr_run_id did not pass Verify Trigger"
    # shellcheck disable=SC2310 # non-zero return triggers fail-closed skip
    dispatch_verify_context_head "$repo" "$wr_run_id" "$wr_run_attempt" "$pr_number" "$head_sha" "$dispatch_artifacts_json" || skip "workflow_dispatch review run $wr_run_id did not review PR #$pr_number head $head_sha"
  elif [[ "$head_sha" != "$wr_head_sha" ]]; then
    skip "workflow_run head $wr_head_sha is stale (PR head is $head_sha)"
  fi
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

find_trusted_pipeline_runs() {
  local repo="$1" head_sha="$2" pr_number="$3"
  gh api "repos/$repo/actions/workflows/on-pull-request-review.yml/runs?head_sha=$head_sha&per_page=20" |
    jq -c --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" \
      "[.workflow_runs // [] | .[] | select($TRUSTED_FILTER)] | sort_by(.id) | reverse | .[]"
}

resolve_latest_pipeline_verdict() {
  local repo="$1" head_sha="$2" pr_number="$3"
  local candidates candidate c_id c_attempt c_suite c_conclusion c_outcome
  fp_run_id=""
  fp_run_attempt="1"
  fp_suite_id=""
  fp_conclusion=""
  fp_outcome="missing"
  candidates="$(find_trusted_pipeline_runs "$repo" "$head_sha" "$pr_number")"
  while IFS= read -r candidate; do
    [[ -n "$candidate" ]] || continue
    c_id="$(jq -r '.id // empty' <<<"$candidate")"
    [[ -n "$c_id" ]] || continue
    c_attempt="$(jq -r '.run_attempt // 1' <<<"$candidate")"
    c_suite="$(jq -r '.check_suite_id // empty' <<<"$candidate")"
    c_conclusion="$(jq -r '.conclusion // empty' <<<"$candidate")"
    c_outcome="$(resolve_merge_verdict "$repo" "$c_id" "$c_attempt" "$c_suite" "$pr_number" "$c_conclusion")"
    if [[ "$c_outcome" == "skipped" ]]; then
      continue
    fi
    fp_run_id="$c_id"
    fp_run_attempt="$c_attempt"
    fp_suite_id="$c_suite"
    fp_conclusion="$c_conclusion"
    fp_outcome="$c_outcome"
    return 0
  done <<<"$candidates"
}

# shellcheck disable=SC2310 # the non-zero return IS the handled case
maybe_rerun_ci_status() {
  local target_repo="$1" target_run_id="$2" target_attempt="$3"
  local prc_jobs prc_jobs_rc job_class att1_jobs att1_rc att1_class rerun_rc
  [[ "$target_run_id" =~ ^[1-9][0-9]*$ ]] || return 1
  prc_jobs_rc=0
  prc_jobs="$(gh api "repos/$target_repo/actions/runs/$target_run_id/attempts/$target_attempt/jobs?per_page=100" 2>/dev/null)" || prc_jobs_rc=$?
  [[ "$prc_jobs_rc" -eq 0 && -n "$prc_jobs" ]] || prc_jobs='{}'
  # shellcheck disable=SC2016
  job_class="$(jq -r '
    (.total_count // 999) as $total
    | (.jobs // []) as $jobs
    | [$jobs[] | select(.status != "completed" or (.conclusion != "success" and .conclusion != "skipped"))] as $failed
    | ($total <= 100 and ($failed | length) > 0 and all($failed[]; .name == "CI Status")) as $only_ci
    | any($jobs[]; .name != "CI Status" and .conclusion != "skipped") as $has_non_skipped_lane
    | any($jobs[]; .name != "CI Status" and .conclusion == "success") as $has_passing_lane
    | if $only_ci and $has_passing_lane then "eligible"
      elif $only_ci and ($has_non_skipped_lane | not) then "contract-only"
      else "ineligible" end
  ' <<<"$prc_jobs")" || return 1
  if [[ "$job_class" == "contract-only" && "$target_attempt" -gt 1 ]]; then
    att1_rc=0
    att1_jobs="$(gh api "repos/$target_repo/actions/runs/$target_run_id/attempts/1/jobs?per_page=100" 2>/dev/null)" || att1_rc=$?
    [[ "$att1_rc" -eq 0 && -n "$att1_jobs" ]] || att1_jobs='{}'
    # shellcheck disable=SC2016
    att1_class="$(jq -r '
      (.total_count // 999) as $total
      | (.jobs // []) as $jobs
      | any($jobs[]; .name != "CI Status" and .conclusion != "skipped") as $has_non_skipped_lane
      | any($jobs[]; .name != "CI Status" and .conclusion == "success") as $has_passing_lane
      | all($jobs[] | select(.name != "CI Status"); .status == "completed" and (.conclusion == "success" or .conclusion == "skipped")) as $other_ok
      | if $total <= 100 and $has_passing_lane and $other_ok then "eligible"
        elif $has_non_skipped_lane then "ineligible"
        else "contract-only" end
    ' <<<"$att1_jobs")" || return 1
    job_class="$att1_class"
  fi
  if [[ "$job_class" == "contract-only" ]]; then
    return 2
  fi
  [[ "$job_class" == "eligible" && "$target_attempt" -lt 3 ]] || return 1
  rerun_rc=0
  gh api -X POST "repos/$target_repo/actions/runs/$target_run_id/rerun-failed-jobs" >/dev/null 2>&1 || rerun_rc=$?
  if [[ "$rerun_rc" -eq 0 ]]; then
    echo "Triggered rerun-failed-jobs on PR Require Checks run $target_run_id (attempt $target_attempt) after Review Pull Request passed."
    return 0
  fi
  echo "::warning::Could not trigger rerun-failed-jobs on PR Require Checks run $target_run_id."
  return 1
}

reconcile_ci_status_rerun() {
  local target_repo="$1" target_sha="$2" target_pr="$3"
  local prc_runs prc_runs_rc prc_candidates candidate prc_run_id prc_status prc_conclusion prc_attempt checked=0 rc=0
  set +e
  prc_runs="$(gh api "repos/$target_repo/actions/workflows/pr-require-checks.yml/runs?head_sha=$target_sha&event=pull_request&per_page=20" 2>/dev/null)"
  prc_runs_rc=$?
  set -e
  [[ "$prc_runs_rc" -eq 0 && -n "$prc_runs" ]] || return 0
  # shellcheck disable=SC2016
  prc_candidates="$(jq -c --arg sha "$target_sha" --arg repo "$target_repo" --argjson pr "$target_pr" '
    [.workflow_runs // [] | .[] | select(
      .path == ".github/workflows/pr-require-checks.yml"
      and .head_sha == $sha
      and .head_repository.full_name == $repo
      and (((.pull_requests // []) | length == 0) or any(.pull_requests // [] | .[]; .number == $pr))
    )] | sort_by(.id) | reverse | .[]' <<<"$prc_runs" 2>/dev/null || true)"
  while IFS= read -r candidate; do
    [[ -n "$candidate" ]] || continue
    checked=$((checked + 1))
    ((checked <= 5)) || break
    prc_run_id="$(jq -r '.id // empty' <<<"$candidate")"
    prc_status="$(jq -r '.status // ""' <<<"$candidate")"
    prc_conclusion="$(jq -r '.conclusion // ""' <<<"$candidate")"
    prc_attempt="$(jq -r '.run_attempt // 1' <<<"$candidate")"
    [[ "$prc_run_id" =~ ^[1-9][0-9]*$ ]] || continue
    if [[ "$prc_status" != "completed" || "$prc_conclusion" != "failure" ]]; then
      break
    fi
    rc=0
    # shellcheck disable=SC2310 # return code distinguishes rerun, ineligible full run, and contract-only skip
    maybe_rerun_ci_status "$target_repo" "$prc_run_id" "$prc_attempt" || rc=$?
    if [[ "$rc" -ne 2 ]]; then
      break
    fi
  done <<<"$prc_candidates"
}

if [[ "$event" == "pull_request_target" ]]; then
  if [[ "$pr_author" == "dependabot[bot]" && "$pr_author_id" == "$DEPENDABOT_BOT_ID" ]]; then
    tier_json="$(classify_dependabot_pr "$repo" "$pr_number" "$head_sha" "$pr_json")"
    tier="$(jq -r '.tier // "review"' <<<"$tier_json")"
    reasons="$(jq -r '(.reasons // []) | join(",")' <<<"$tier_json")"
    if [[ "$tier" != "auto" ]]; then
      resolve_latest_pipeline_verdict "$repo" "$head_sha" "$pr_number"
      if [[ "$fp_outcome" != "pass" ]]; then
        skip "Dependabot PR #$pr_number is review-tier (${reasons:-policy}); awaiting Review Pull Request verdict"
      fi
      missing_reviews="$(list_missing_reviews "$repo" "$fp_run_id")"
      [[ -z "$missing_reviews" ]] || skip "Dependabot PR #$pr_number is review-tier (${reasons:-policy}); reviews not confirmed in run $fp_run_id: $missing_reviews"
    fi
  else
    skip "pull_request_target merge trigger applies only to verified dependabot[bot] PRs"
  fi
  if [[ "$has_hold_label" == "true" ]]; then
    emit proceed true
    emit pr-number "$pr_number"
    emit head-sha "$head_sha"
    emit base-ref "$base_ref"
    emit pipeline-outcome hold
    emit verify-hold true
    emit is-fork "$is_fork"
    emit is-draft "$is_draft"
    exit 0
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
    and (((.pull_requests // []) | length == 0) or any(.pull_requests // [] | .[]; .number == $pr))
  '
  checks_run="$(gh api "repos/$repo/actions/runs/$wr_run_id" |
    jq -c --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" "select($CHECKS_FAIL_FILTER) // {}")"
  [[ "$checks_run" != "{}" && -n "$checks_run" ]] || skip "workflow_run $wr_run_id failed trusted failed pr-require-checks verification"
  prc_attempt="$(jq -r '.run_attempt // 1' <<<"$checks_run")"
  resolve_latest_pipeline_verdict "$repo" "$head_sha" "$pr_number"
  if [[ "$fp_outcome" == "pass" ]]; then
    prc_rc=0
    # shellcheck disable=SC2310 # return code distinguishes rerun, ineligible full run, and contract-only skip
    maybe_rerun_ci_status "$repo" "$wr_run_id" "$prc_attempt" || prc_rc=$?
    if [[ "$prc_rc" -eq 2 ]]; then
      reconcile_ci_status_rerun "$repo" "$head_sha" "$pr_number"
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
    and (((.pull_requests // []) | length == 0) or any(.pull_requests // [] | .[]; .number == $pr))
  '
  checks_run="$(gh api "repos/$repo/actions/runs/$wr_run_id" |
    jq -c --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" "select($CHECKS_RUN_FILTER) // {}")"
  [[ "$checks_run" != "{}" && -n "$checks_run" ]] || skip "workflow_run $wr_run_id failed trusted pr-require-checks verification"

  tier_json="$(classify_dependabot_pr "$repo" "$pr_number" "$head_sha" "$pr_json")"
  tier="$(jq -r '.tier // "review"' <<<"$tier_json")"
  reasons="$(jq -r '(.reasons // []) | join(",")' <<<"$tier_json")"
  if [[ "$tier" != "auto" ]]; then
    resolve_latest_pipeline_verdict "$repo" "$head_sha" "$pr_number"
    if [[ "$fp_outcome" != "pass" ]]; then
      skip "Dependabot PR #$pr_number is review-tier (${reasons:-policy}); awaiting Review Pull Request verdict"
    fi
    missing_reviews="$(list_missing_reviews "$repo" "$fp_run_id")"
    [[ -z "$missing_reviews" ]] || skip "Dependabot PR #$pr_number is review-tier (${reasons:-policy}); reviews not confirmed in run $fp_run_id: $missing_reviews"
  fi
  if [[ "$has_hold_label" == "true" ]]; then
    emit proceed true
    emit pr-number "$pr_number"
    emit head-sha "$head_sha"
    emit base-ref "$base_ref"
    emit pipeline-outcome hold
    emit verify-hold true
    emit is-fork "$is_fork"
    emit is-draft "$is_draft"
    exit 0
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

dispatch_resolved_outcome=""
if [[ "$event" == "workflow_run" ]]; then
  if [[ "$dispatch_review_run" != "true" ]]; then
    run_json="$(gh api "repos/$repo/actions/runs/$wr_run_id" |
      jq -c --arg sha "$head_sha" --arg repo "$repo" --argjson pr "$pr_number" "select($TRUSTED_FILTER) // {}")"
    [[ "$run_json" != "{}" && -n "$run_json" ]] || skip "workflow_run $wr_run_id failed trusted on-pull-request-review verification"
    wr_run_attempt="$(jq -r '.run_attempt // 1' <<<"$run_json")"
    wr_suite_id="$(jq -r '.check_suite_id // empty' <<<"$run_json")"
    wr_conclusion="$(jq -r '.conclusion // empty' <<<"$run_json")"
  fi
else
  resolve_latest_pipeline_verdict "$repo" "$head_sha" "$pr_number"
  wr_run_id="$fp_run_id"
  wr_run_attempt="$fp_run_attempt"
  wr_suite_id="$fp_suite_id"
  wr_conclusion="$fp_conclusion"
  dispatch_resolved_outcome="$fp_outcome"
fi

explicit_review_block="false"
if [[ "$event" == "workflow_dispatch" && -z "$wr_run_id" && "$pr_author" == "dependabot[bot]" && "$pr_author_id" == "$DEPENDABOT_BOT_ID" ]]; then
  tier_json="$(classify_dependabot_pr "$repo" "$pr_number" "$head_sha" "$pr_json")"
  tier="$(jq -r '.tier // "review"' <<<"$tier_json")"
  if [[ "$has_hold_label" == "true" ]]; then
    pipeline_outcome="hold"
  elif [[ "$tier" == "auto" ]]; then
    ci_conclusion="$(gh api "repos/$repo/commits/$head_sha/check-runs?check_name=CI%20Status&filter=latest&per_page=20" |
      jq -r '[.check_runs // [] | .[] | select(.app.slug == "github-actions" and .status == "completed")] | sort_by(.id) | last | .conclusion // "missing"')"
    if [[ "$ci_conclusion" == "success" ]]; then
      pipeline_outcome="pass"
    elif [[ "$ci_conclusion" == "missing" ]]; then
      skip "Dependabot auto-tier PR #$pr_number awaiting CI Status completion on $head_sha"
    else
      pipeline_outcome="hold"
      explicit_review_block="true"
    fi
  else
    skip "Dependabot review-tier PR #$pr_number awaiting Review Pull Request verdict on $head_sha"
  fi
else
  if [[ -n "$dispatch_resolved_outcome" ]]; then
    if [[ "$dispatch_resolved_outcome" == "missing" ]]; then
      if [[ "$has_hold_label" == "true" ]]; then
        pipeline_outcome="hold"
      else
        skip "PR #$pr_number has no completed Review Pull Request verdict yet for $head_sha and no active hold label"
      fi
    else
      pipeline_outcome="$dispatch_resolved_outcome"
    fi
  else
    pipeline_outcome="$(resolve_merge_verdict "$repo" "$wr_run_id" "$wr_run_attempt" "$wr_suite_id" "$pr_number" "$wr_conclusion")"
  fi
  if [[ "$pipeline_outcome" == "skipped" ]]; then
    skip "On Pull Request Review run $wr_run_id skipped Review Pull Request (no-op twin or exempt trigger)"
  fi
  if [[ "$pipeline_outcome" == "pass" && "$pr_author" == "dependabot[bot]" && "$pr_author_id" == "$DEPENDABOT_BOT_ID" ]]; then
    tier_json="$(classify_dependabot_pr "$repo" "$pr_number" "$head_sha" "$pr_json")"
    tier="$(jq -r '.tier // "review"' <<<"$tier_json")"
    if [[ "$tier" != "auto" ]]; then
      reasons="$(jq -r '(.reasons // []) | join(",")' <<<"$tier_json")"
      missing_reviews="$(list_missing_reviews "$repo" "$wr_run_id")"
      only_unreadable="$(jq -r '(.reasons // []) | length > 0 and all(.[]; startswith("policy-unreadable:") or startswith("automation-config-unreadable:") or endswith("-unavailable-or-truncated"))' <<<"$tier_json" 2>/dev/null || printf 'true\n')"
      if [[ "$missing_reviews" == unreadable* || (-n "$missing_reviews" && "$only_unreadable" == "true") ]]; then
        skip "Dependabot PR #$pr_number could not be checked (${reasons:-policy}); reviews not confirmed in run $wr_run_id: $missing_reviews"
      fi
      if [[ -n "$missing_reviews" ]]; then
        echo "Dependabot PR #$pr_number is review-tier (${reasons:-policy}); reviews not confirmed in run $wr_run_id: $missing_reviews"
        pipeline_outcome="hold"
        explicit_review_block="true"
      fi
    fi
  fi
fi

verify_hold="false"
if [[ "$has_hold_label" == "true" ]]; then
  verify_hold="true"
  if [[ "$pipeline_outcome" != "fail" ]]; then
    pipeline_outcome="hold"
  fi
elif [[ "$pipeline_outcome" == "fail" ]]; then
  verify_hold="true"
elif [[ "$pipeline_outcome" == "hold" ]]; then
  if [[ "$auto_merge_armed" == "true" && "$explicit_review_block" != "true" ]]; then
    # shellcheck disable=SC2310 # non-zero return means no explicit failure verdict
    verdict_has_explicit_failure "$repo" "$wr_run_id" "$wr_run_attempt" "$pr_number" ||
      skip "PR #$pr_number has Auto-Merge armed with no active hold label and no explicit failed verdict in review run ${wr_run_id:-none}"
  fi
  verify_hold="true"
elif [[ "$pipeline_outcome" == "pass" ]]; then
  if [[ "$event" == "workflow_dispatch" || ("$event" == "workflow_run" && "$wr_run_path" == ".github/workflows/on-pull-request-review.yml") ]]; then
    reconcile_ci_status_rerun "$repo" "$head_sha" "$pr_number"
  fi
else
  skip "PR #$pr_number resolved unrecognized pipeline outcome '${pipeline_outcome:-}'"
fi

emit proceed true
emit pr-number "$pr_number"
emit head-sha "$head_sha"
emit base-ref "$base_ref"
emit pipeline-outcome "$pipeline_outcome"
emit verify-hold "$verify_hold"
emit is-fork "$is_fork"
emit is-draft "$is_draft"
