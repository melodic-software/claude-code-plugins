# shellcheck shell=bash

verdict_jobs_is_skipped_noop() {
  local jobs_json="$1"
  local matched
  # shellcheck disable=SC2016
  matched="$(jq -rs '
    [ .[] | .jobs // [] | .[] ] as $jobs
    | ($jobs | length > 0)
      and (all($jobs[]; .status == "completed" and (.conclusion == "success" or .conclusion == "skipped")))
      and (any($jobs[]; .name == "Resolve Review Trigger" and .conclusion == "success"))
      and (any($jobs[]; .name == "Review Pull Request" and .conclusion == "skipped"))
      and (any($jobs[]; .name == "Review Pull Request / Publish Pipeline Verdict") | not)
    | tostring' <<<"$jobs_json" 2>/dev/null || printf 'false\n')"
  [[ "$matched" == "true" ]]
}

verdict_telemetry() {
  local repo="$1" run_id="$2" run_attempt="$3" pr_number="$4" artifacts_json artifact_id tmp_dir telemetry_jsonl
  artifacts_json="$(gh api --paginate "repos/$repo/actions/runs/$run_id/artifacts?per_page=100")" || return 0
  artifact_id="$(jq -rs \
    --arg name "automation-otel-review-${pr_number}-${run_id}-${run_attempt}" \
    --argjson run_id "$run_id" '
    [ .[] | .artifacts // [] | .[]
      | select(.name == $name and .expired == false and ((.workflow_run.id // 0) == $run_id)) ]
    | sort_by(.id) | last | .id // empty' <<<"$artifacts_json")"
  [[ "$artifact_id" =~ ^[1-9][0-9]*$ ]] || return 0
  tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/verdict-artifact.XXXXXX")"
  if ! gh api "repos/$repo/actions/artifacts/$artifact_id/zip" >"$tmp_dir/artifact.zip" 2>/dev/null; then
    rm -rf "$tmp_dir"
    return 0
  fi
  if ! telemetry_jsonl="$(unzip -p "$tmp_dir/artifact.zip" telemetry.jsonl 2>/dev/null)" || [[ -z "$telemetry_jsonl" ]]; then
    rm -rf "$tmp_dir"
    return 0
  fi
  rm -rf "$tmp_dir"
  printf '%s\n' "$telemetry_jsonl"
}

verdict_recorded_base() {
  local telemetry_jsonl="$1" run_id="$2" run_attempt="$3" pr_number="$4" repo="${5:-}"
  # shellcheck disable=SC2016
  jq -rs --arg run_id "$run_id" --arg attempt "$run_attempt" --arg pr "$pr_number" --arg repo "$repo" '
    [ .[] | select(.schemaVersion == 1
        and .eventType == "stage.completed"
        and .stage == "review"
        and .status == "completed"
        and ($repo == "" or (.repository // "") == $repo)
        and (.workItemRef == null or ((.workItemRef.id // "") | tostring) == $pr)
        and .dispatchMetadata.capability == "pull-request-review"
        and .dispatchMetadata.outcome == "success"
        and .dispatchMetadata.entityKind == "pr"
        and ((.dispatchMetadata.entityId // "") | tostring) == $pr
        and ((.dispatchMetadata.runId // "") | tostring) == $run_id
        and ((.dispatchMetadata.runAttempt // "") | tostring) == $attempt
        and ((.runRef.id // "") | tostring) == $run_id
        and ((.runRef.attempt // "") | tostring) == $attempt)
      | (.dispatchMetadata.baseRef // "") | tostring ]
    | if length == 0 or any(.[]; . == "") then ""
      else unique | if length == 1 then .[0] else "~several" end end' <<<"$telemetry_jsonl" 2>/dev/null || printf '\n'
}

resolve_verdict_from_run() {
  local allow_noop_skipped="false"
  if [[ "${1:-}" == "--allow-noop-skipped" ]]; then
    allow_noop_skipped="true"
    shift
  fi
  local repo="$1" run_id="$2" run_attempt="$3" suite_id="$4" pr_number="$5" wr_conclusion="$6"
  local check_base="false" expected_base="${7:-}"
  [[ $# -ge 7 ]] && check_base="true"
  local jobs_json verdict_job_conclusion telemetry_jsonl

  [[ "$wr_conclusion" == "success" ]] || {
    printf 'fail\n'
    return 0
  }
  [[ "$run_id" =~ ^[1-9][0-9]*$ && "$run_attempt" =~ ^[1-9][0-9]*$ ]] || {
    printf 'hold\n'
    return 0
  }

  jobs_json="$(gh api --paginate "repos/$repo/actions/runs/$run_id/jobs?per_page=100")"
  verdict_job_conclusion="$(jq -rs '
    [ .[] | .jobs // [] | .[] | select(.name == "Review Pull Request / Publish Pipeline Verdict" and .status == "completed") ]
    | sort_by(.id) | last | .conclusion // "missing"' <<<"$jobs_json")"
  if [[ "$verdict_job_conclusion" != "success" ]]; then
    # shellcheck disable=SC2310 # non-zero return IS the handled non-noop case
    if [[ "$verdict_job_conclusion" == "missing" && "$allow_noop_skipped" == "true" ]] && verdict_jobs_is_skipped_noop "$jobs_json"; then
      printf 'skipped\n'
      return 0
    fi
    printf 'fail\n'
    return 0
  fi

  if [[ "$suite_id" =~ ^[1-9][0-9]*$ ]]; then
    local checks_json check_conclusion
    checks_json="$(gh api "repos/$repo/check-suites/$suite_id/check-runs?check_name=Review%20Pull%20Request%20%2F%20Publish%20Pipeline%20Verdict&per_page=20")"
    check_conclusion="$(jq -r '[.check_runs // [] | .[] | select(.app.slug == "github-actions" and .status == "completed")] | sort_by(.id) | last | .conclusion // "missing"' <<<"$checks_json")"
    if [[ "$check_conclusion" != "success" ]]; then
      printf 'fail\n'
      return 0
    fi
  fi

  # shellcheck disable=SC2311 # verdict_telemetry returns empty on failure so caller holds
  telemetry_jsonl="$(verdict_telemetry "$repo" "$run_id" "$run_attempt" "$pr_number")"
  if [[ -z "$telemetry_jsonl" ]]; then
    printf 'hold\n'
    return 0
  fi

  local verified
  # shellcheck disable=SC2016
  verified="$(jq -rs \
    --arg run_id "$run_id" \
    --arg attempt "$run_attempt" \
    --arg pr "$pr_number" \
    --arg repo "$repo" '
    (any(.[];
      .schemaVersion == 1
      and .eventType == "stage.completed"
      and .stage == "review"
      and .status == "completed"
      and (.repository // "") == $repo
      and (.workItemRef == null or ((.workItemRef.id // "") | tostring) == $pr)
      and ((.runRef.id // "") | tostring) == $run_id
      and ((.runRef.attempt // "") | tostring) == $attempt
      and .dispatchMetadata.capability == "pull-request-review"
      and .dispatchMetadata.outcome == "success"
      and .dispatchMetadata.entityKind == "pr"
      and ((.dispatchMetadata.entityId // "") | tostring) == $pr
      and ((.dispatchMetadata.runId // "") | tostring) == $run_id
      and ((.dispatchMetadata.runAttempt // "") | tostring) == $attempt)
    and any(.[];
      (.resourceSpans[0].scopeSpans[0].spans[0].attributes // []) as $attrs
      | (($attrs[] | select(.key == "automation.stage") | .value.stringValue) == "review")
      and (($attrs[] | select(.key == "automation.capability") | .value.stringValue) == "pull-request-review")
      and (($attrs[] | select(.key == "automation.status") | .value.stringValue) == "pass")
      and (($attrs[] | select(.key == "cicd.pipeline.run.id") | .value.stringValue) == $run_id)
      and ([$attrs[] | select(.key == "automation.entity.kind") | .value.stringValue] as $ekinds
        | ($ekinds | length) == 0 or (($ekinds | length) == 1 and $ekinds[0] == "pr"))
      and ([$attrs[] | select(.key == "automation.entity.id") | .value.stringValue] as $eids
        | ($eids | length) == 0 or (($eids | length) == 1 and $eids[0] == $pr))
      and ([$attrs[] | select(.key == "automation.repository") | .value.stringValue] as $erepos
        | ($erepos | length) == 0 or (($erepos | length) == 1 and $erepos[0] == $repo))
      and ((.resourceSpans[0].scopeSpans[0].spans[0].status.code // 0) == 1)))
    | tostring' <<<"$telemetry_jsonl" 2>/dev/null || printf 'false\n')"

  if [[ "$verified" != "true" ]]; then
    printf 'hold\n'
    return 0
  fi
  if [[ "$check_base" == "true" ]]; then
    local recorded_base
    # shellcheck disable=SC2311 # verdict_recorded_base returns empty on failure so caller holds
    recorded_base="$(verdict_recorded_base "$telemetry_jsonl" "$run_id" "$run_attempt" "$pr_number" "$repo")"
    if [[ "$recorded_base" == "~several" ]]; then
      printf '::notice::Review run %s records more than one base branch for #%s; run a fresh review.\n' "$run_id" "$pr_number" >&2
      printf 'hold\n'
      return 0
    fi
    if [[ -z "$recorded_base" ]]; then
      printf '::notice::Review run %s does not record the base branch it checked; run a fresh review of #%s.\n' "$run_id" "$pr_number" >&2
      printf 'hold\n'
      return 0
    fi
    if [[ -z "$expected_base" ]]; then
      printf '::notice::Could not read the base branch of #%s; holding the verdict of review run %s.\n' "$pr_number" "$run_id" >&2
      printf 'hold\n'
      return 0
    fi
    if [[ "$recorded_base" != "$expected_base" ]]; then
      printf "::notice::Review run %s checked #%s against '%s', and its base branch is now '%s'; run a fresh review.\n" "$run_id" "$pr_number" "$recorded_base" "$expected_base" >&2
      printf 'hold\n'
      return 0
    fi
  fi
  printf 'pass\n'
}

dispatch_extract_unique_review_pr() {
  local run_id="$1" run_attempt="$2" artifacts_json="$3" pr=""
  [[ "$run_id" =~ ^[1-9][0-9]*$ && "$run_attempt" =~ ^[1-9][0-9]*$ && -n "$artifacts_json" ]] || return 1
  # shellcheck disable=SC2016
  pr="$(jq -rs --arg run_id "$run_id" --arg attempt "$run_attempt" --argjson run_id_num "$run_id" '
    if length == 0 or any(.[]; type != "object" or (.artifacts | type) != "array") then
      empty
    else
      [ .[] | .artifacts[] | select((.workflow_run.id // 0) == $run_id_num) ] as $arts
      | ([ $arts[] | (.name // "")
          | select(test("^automation-otel-review-[1-9][0-9]*-" + $run_id + "-" + $attempt + "$"))
          | capture("^automation-otel-review-(?<pr>[1-9][0-9]*)-").pr ] | unique) as $prs
      | if ($prs | length) != 1 then empty
        else
          $prs[0] as $pr
          | ("automation-pr-context-" + $pr + "-" + $attempt) as $ctx_name
          | ("-" + $attempt) as $ctx_suffix
          | if any($arts[]; ((.name // "") | startswith("automation-pr-context-") and endswith($ctx_suffix)) and (.name // "") != $ctx_name) then empty
            else $pr end
        end
    end' <<<"$artifacts_json" 2>/dev/null || true)"
  [[ "$pr" =~ ^[1-9][0-9]*$ ]] || return 1
  printf '%s\n' "$pr"
}

dispatch_verify_trigger_check() {
  local repo="$1" suite_id="$2" checks_json="" checks_rc=0 conclusion="missing"
  [[ "$suite_id" =~ ^[1-9][0-9]*$ ]] || return 1
  set +e
  checks_json="$(gh api "repos/$repo/check-suites/$suite_id/check-runs?check_name=Verify%20Trigger%20%2F%20Verify%20Trigger&per_page=20" 2>/dev/null)"
  checks_rc=$?
  set -e
  [[ "$checks_rc" -eq 0 && -n "$checks_json" ]] || return 1
  conclusion="$(jq -r '
    [.check_runs // [] | .[] | select(.app.slug == "github-actions" and .name == "Verify Trigger / Verify Trigger" and .status == "completed")]
    | sort_by(.id) | last | .conclusion // "missing"' <<<"$checks_json" 2>/dev/null || printf 'missing\n')"
  [[ "$conclusion" == "success" ]]
}

dispatch_verify_context_head() {
  local repo="$1" run_id="$2" run_attempt="$3" pr_number="$4" expected_sha="$5" artifacts_json="$6"
  [[ "$run_id" =~ ^[1-9][0-9]*$ && "$run_attempt" =~ ^[1-9][0-9]*$ && "$pr_number" =~ ^[1-9][0-9]*$ && "$expected_sha" =~ ^[0-9a-f]{40}$ && -n "$artifacts_json" ]] || return 1
  local ctx_id="" tmp_dir="" summary_json="" matched="false"
  # shellcheck disable=SC2016
  ctx_id="$(jq -rs --arg name "automation-pr-context-${pr_number}-${run_attempt}" --argjson run_id "$run_id" '
    [ .[] | .artifacts // [] | .[]
      | select(.name == $name and .expired == false and ((.workflow_run.id // 0) == $run_id)) ]
    | sort_by(.id) | last | .id // empty' <<<"$artifacts_json" 2>/dev/null || true)"
  [[ "$ctx_id" =~ ^[1-9][0-9]*$ ]] || return 1
  tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/dispatch-ctx.XXXXXX")"
  if ! gh api "repos/$repo/actions/artifacts/$ctx_id/zip" >"$tmp_dir/ctx.zip" 2>/dev/null; then
    rm -rf "$tmp_dir"
    return 1
  fi
  if ! summary_json="$(unzip -p "$tmp_dir/ctx.zip" partition-summary.json 2>/dev/null)" || [[ -z "$summary_json" ]]; then
    rm -rf "$tmp_dir"
    return 1
  fi
  rm -rf "$tmp_dir"
  # shellcheck disable=SC2016
  matched="$(jq -r --argjson pr "$pr_number" --arg sha "$expected_sha" '
    (type == "object" and (.pr_number // null) == $pr and (.head_sha // "") == $sha) | tostring' <<<"$summary_json" 2>/dev/null || printf 'false\n')"
  [[ "$matched" == "true" ]]
}

dispatch_filter_trusted_run() {
  local raw_run="$1" wr_sha="$2" repo="$3"
  # shellcheck disable=SC2016
  jq -c --arg wr_sha "$wr_sha" --arg repo "$repo" '
    select(
      .path == ".github/workflows/on-pull-request-review.yml"
      and .event == "workflow_dispatch"
      and .head_branch == "main"
      and .head_sha == $wr_sha
      and .head_repository.full_name == $repo
      and .status == "completed"
      and .conclusion != "skipped"
      and (((.pull_requests // []) | length) == 0)
      and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main" and .ref == "refs/heads/main")
      and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/verify-trigger.yml@main" and .ref == "refs/heads/main")
    ) // {}' <<<"$raw_run" 2>/dev/null || printf '{}'
}

dispatch_verify_actor() {
  local run_json="$1" actors_file="" humans_json="" actor_ok="false"
  if [[ -n "${TRUSTED_ACTORS_FILE:-}" ]]; then
    actors_file="$TRUSTED_ACTORS_FILE"
  elif [[ -n "${STANDARDS_POLICY_FILE:-}" ]]; then
    local sibling="${STANDARDS_POLICY_FILE%/*/*}/trusted-actors/trusted-actors.json"
    if [[ -r "$sibling" ]]; then
      actors_file="$sibling"
    fi
  fi
  if [[ -n "$actors_file" ]]; then
    [[ -r "$actors_file" ]] || return 1
    humans_json="$(jq -ec '[.actors[] | select(.kind == "human" and (.id | type) == "number" and .id >= 1 and (.id == (.id | floor))) | .id] | select(length > 0)' "$actors_file" 2>/dev/null)" || return 1
    # shellcheck disable=SC2016
    actor_ok="$(jq -r --argjson humans "$humans_json" '
      (.actor.type // "") == "User"
      and ((.actor.id | type) == "number") and .actor.id > 0
      and (.triggering_actor.type // "") == "User"
      and ((.triggering_actor.id | type) == "number") and .triggering_actor.id > 0
      and (.actor.id as $a | any($humans[]; . == $a))
      and (.triggering_actor.id as $t | any($humans[]; . == $t))
    ' <<<"$run_json" 2>/dev/null || printf 'false\n')"
  else
    actor_ok="$(jq -r '
      (.actor.type // "") == "User"
      and ((.actor.id | type) == "number") and .actor.id > 0
      and (.triggering_actor.type // "") == "User"
      and ((.triggering_actor.id | type) == "number") and .triggering_actor.id > 0
    ' <<<"$run_json" 2>/dev/null || printf 'false\n')"
  fi
  [[ "$actor_ok" == "true" ]]
}
