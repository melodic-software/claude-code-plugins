# shellcheck shell=bash

cb_cli="${CIRCUIT_BREAKER_CLI:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../capabilities/plugin-release/run-circuit-breaker.ts}"

write_summary() {
  if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    printf '%s\n' "$1" >>"$GITHUB_STEP_SUMMARY"
  fi
}

ejections_on_head() {
  jq -c '
    (.timelineItems.nodes // []) as $nodes
    | ([$nodes | to_entries[] | select(.value.__typename == "HeadRefForcePushedEvent") | .key] | max // -1) as $last_fp
    | [$nodes[($last_fp + 1):][]
      | select((.__typename == null or .__typename == "RemovedFromMergeQueueEvent") and .reason != null)
      | {reason: .reason, createdAt: (.createdAt // ""), beforeCommitOid: (.beforeCommit.oid // null), onCurrentHead: true}]
  '
}

run_breaker() {
  local cfg="${PIPELINE_CONFIG_FILE:-config/pr-pipeline.yaml}"
  if [[ ! -r $cfg && -z "${PIPELINE_CONFIG_FILE:-}" && -r docs/conventions/pr-pipeline.yaml ]]; then
    cfg="docs/conventions/pr-pipeline.yaml"
  fi
  if [[ ! -r $cfg ]]; then
    cfg=""
  fi
  PIPELINE_CONFIG_FILE="$cfg" node "$cb_cli" "$1"
}
