# shellcheck shell=bash

resolve_verdict_from_run() {
  local repo="$1" run_id="$2" run_attempt="$3" suite_id="$4" pr_number="$5" wr_conclusion="$6"
  local jobs_json verdict_job_conclusion artifacts_json artifact_id tmp_dir telemetry_jsonl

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
    [ .[] | .jobs // [] | .[] | select(.name == "PR Pipeline / Publish Pipeline Verdict" and .status == "completed") ]
    | sort_by(.id) | last | .conclusion // "missing"' <<<"$jobs_json")"
  if [[ "$verdict_job_conclusion" != "success" ]]; then
    printf 'fail\n'
    return 0
  fi

  if [[ "$suite_id" =~ ^[1-9][0-9]*$ ]]; then
    local checks_json check_conclusion
    checks_json="$(gh api "repos/$repo/check-suites/$suite_id/check-runs?check_name=PR%20Pipeline%20%2F%20Publish%20Pipeline%20Verdict&per_page=20")"
    check_conclusion="$(jq -r '[.check_runs // [] | .[] | select(.app.slug == "github-actions" and .status == "completed")] | sort_by(.id) | last | .conclusion // "missing"' <<<"$checks_json")"
    if [[ "$check_conclusion" != "success" ]]; then
      printf 'fail\n'
      return 0
    fi
  fi

  artifacts_json="$(gh api --paginate "repos/$repo/actions/runs/$run_id/artifacts?per_page=100")"
  artifact_id="$(jq -rs \
    --arg name "factory-telemetry-pr-pipeline-${pr_number}-${run_attempt}" \
    --argjson run_id "$run_id" '
    [ .[] | .artifacts // [] | .[]
      | select(.name == $name and .expired == false and ((.workflow_run.id // 0) == $run_id)) ]
    | sort_by(.id) | last | .id // empty' <<<"$artifacts_json")"
  [[ "$artifact_id" =~ ^[1-9][0-9]*$ ]] || {
    printf 'hold\n'
    return 0
  }

  tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/verdict-artifact.XXXXXX")"
  if ! gh api "repos/$repo/actions/artifacts/$artifact_id/zip" >"$tmp_dir/artifact.zip" 2>/dev/null; then
    rm -rf "$tmp_dir"
    printf 'hold\n'
    return 0
  fi
  if ! telemetry_jsonl="$(unzip -p "$tmp_dir/artifact.zip" telemetry.jsonl 2>/dev/null)" || [[ -z "$telemetry_jsonl" ]]; then
    if ! telemetry_jsonl="$(unzip -p "$tmp_dir/artifact.zip" factory-pr-pipeline-telemetry.jsonl 2>/dev/null)"; then
      rm -rf "$tmp_dir"
      printf 'hold\n'
      return 0
    fi
  fi
  rm -rf "$tmp_dir"
  [[ -n "$telemetry_jsonl" ]] || {
    printf 'hold\n'
    return 0
  }

  local verified
  # shellcheck disable=SC2016
  verified="$(jq -rs \
    --arg run_id "$run_id" \
    --arg attempt "$run_attempt" \
    --arg pr "$pr_number" '
    (any(.[];
      .kind == "lane-outcome"
      and .lane == "pr-pipeline"
      and .stage == "pr-pipeline"
      and ((.runId // "") | tostring) == $run_id
      and ((.runAttempt // "") | tostring) == $attempt
      and .entityKind == "pr"
      and ((.entityId // "") | tostring) == $pr
      and .outcome == "success")
    and any(.[];
      (.resourceSpans[0].scopeSpans[0].spans[0].attributes // []) as $attrs
      | (($attrs[] | select(.key == "cicd.pipeline.name") | .value.stringValue) == "factory-pr-pipeline")
      and (($attrs[] | select(.key == "cicd.pipeline.task.name") | .value.stringValue) == "publish-pipeline-verdict")
      and (($attrs[] | select(.key == "cicd.pipeline.run.id") | .value.stringValue) == $run_id)
      and (($attrs[] | select(.key == "cicd.pipeline.task.run.result") | .value.stringValue) == "success")
      and (($attrs[] | select(.key == "factory.entity.kind") | .value.stringValue) == "pr")
      and (($attrs[] | select(.key == "factory.entity.id") | .value.stringValue) == $pr)))
    | tostring' <<<"$telemetry_jsonl" 2>/dev/null || printf 'false\n')"

  if [[ "$verified" == "true" ]]; then
    printf 'pass\n'
  else
    printf 'hold\n'
  fi
}
