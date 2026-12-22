#!/usr/bin/env bash
set -euo pipefail
: "${GITHUB_REPOSITORY:?}" "${GITHUB_OUTPUT:?}" "${GITHUB_EVENT_NAME:?}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cb_cli="${CIRCUIT_BREAKER_CLI:-$here/../../capabilities/plugin-release/run-circuit-breaker.ts}"
settle_minutes=120

write_summary() {
  if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    printf '%s\n' "$1" >>"$GITHUB_STEP_SUMMARY"
  fi
}

rebuild() {
  local head=$1 ci=$2 annotation=$3 why=$4 unfinished="" running=""
  if [[ $GITHUB_EVENT_NAME == push ]]; then
    if [[ -z $ci ]]; then
      ci="$("$here/ci-status.sh" "$head")"
    fi
    if [[ $ci != pending ]]; then
      unfinished="$("$here/ci-status.sh" --unfinished "$head")"
      running=${unfinished:+ (${unfinished//$'\n'/, })}
    fi
  fi
  if [[ $ci == pending || -n $unfinished ]]; then
    echo "::notice::$why; its checks are running or have not started$running, so a later run decides again."
    printf 'rebuild=false\ndeferred=true\n' >>"$GITHUB_OUTPUT"
    write_summary "- **Release PR decision:** Deferred ($why; checks still running or pending$running)."
  else
    echo "$annotation$why; rebuilding."
    echo "rebuild=true" >>"$GITHUB_OUTPUT"
    write_summary "- **Release PR decision:** Rebuilding ($why)."
  fi
}

map_ci_state() {
  case "${1:-}" in
    success | pending | failure) printf '%s' "$1" ;;
    *) printf 'none' ;;
  esac
}

run_circuit_breaker() {
  local pr_number=$1 head=$2 base_sha=$3 main_sha=$4 mergeable=$5 ci_state=$6 touched=$7 rebuilds=$8 ejections=$9
  local cfg="${PIPELINE_CONFIG_FILE:-docs/conventions/pr-pipeline.yaml}"
  if [[ ! -r $cfg ]]; then
    cfg=""
  fi
  jq -cn \
    --argjson prNumber "$pr_number" \
    --arg headSha "$head" \
    --arg baseSha "$base_sha" \
    --arg currentMainSha "$main_sha" \
    --arg mergeable "$mergeable" \
    --arg prCiState "$ci_state" \
    --argjson mainTouchedReleaseFiles "$touched" \
    --argjson rebuildsOnCurrentBase "$rebuilds" \
    --argjson ejectionsOnHead "$ejections" \
    '{
      prNumber: $prNumber,
      headSha: $headSha,
      baseSha: $baseSha,
      currentMainSha: $currentMainSha,
      isInMergeQueue: false,
      hasHoldLabel: false,
      mergeable: $mergeable,
      prCiState: $prCiState,
      mainTouchedReleaseFiles: $mainTouchedReleaseFiles,
      rebuildsOnCurrentBase: $rebuildsOnCurrentBase,
      ejectionsOnHead: $ejectionsOnHead
    }' | PIPELINE_CONFIG_FILE="$cfg" node "$cb_cli" evaluate
}

emit_trip_or_hold() {
  local decision_json=$1 action reason detail
  cb_handled=false
  action="$(jq -r '.action' <<<"$decision_json")"
  reason="$(jq -r '.reason // ""' <<<"$decision_json")"
  detail="$(jq -r '.detail // ""' <<<"$decision_json")"
  if [[ $action == trip-blocker ]]; then
    echo "::warning::Release circuit breaker tripped ($reason): $detail"
    printf 'rebuild=false\ntripped=true\ncircuit-action=trip-blocker\ntrip-json=%s\n' "$decision_json" >>"$GITHUB_OUTPUT"
    write_summary "- **Release PR decision:** Circuit breaker tripped (\`$reason\`): $detail"
    cb_handled=true
    return 0
  fi
  if [[ $action == hold-waiting-for-main && ($reason == blocker-active-for-base || $reason == auto-resume-disabled) ]]; then
    echo "::notice::Release circuit breaker holding ($reason): $detail"
    printf 'rebuild=false\nheld=true\ncircuit-action=hold-waiting-for-main\n' >>"$GITHUB_OUTPUT"
    write_summary "- **Release PR decision:** Circuit breaker holding (\`$reason\`): $detail"
    cb_handled=true
    return 0
  fi
}

decide() {
  local main_sha=$1 pr id number head mergeable node_json queued ejections_json rebuilds_on_base
  local held="" ci="" ci_state="none" rc=0 why built age base_sha="" decision_json cb_action cb_detail cb_handled=false
  pr="$(gh pr list --repo "$GITHUB_REPOSITORY" --head release/plugins --base main --state open \
    --json id,number,headRefOid,mergeable,isCrossRepository,labels --jq '[.[] | select(.isCrossRepository | not)][0] // empty')"
  if [[ -z $pr ]]; then
    echo "No release pull request is open; building one."
    printf 'found=false\nrebuild=true\n' >>"$GITHUB_OUTPUT"
    write_summary "- **Release PR decision:** No open release PR; checking pending fragments to build one."
    return
  fi
  number="$(jq -r .number <<<"$pr")"
  head="$(jq -r .headRefOid <<<"$pr")"
  id="$(jq -r .id <<<"$pr")"
  mergeable="$(jq -r '.mergeable // "UNKNOWN"' <<<"$pr")"
  printf 'found=true\nid=%s\nnumber=%s\nhead=%s\n' "$id" "$number" "$head" >>"$GITHUB_OUTPUT"
  # A failed lookup stops the run here, before any ref write.
  # shellcheck disable=SC2016  # the $ names are GraphQL variables, not shell
  node_json="$(gh api graphql -f id="$id" \
    -f query='query($id: ID!) { node(id: $id) { ... on PullRequest { isInMergeQueue timelineItems(last: 25, itemTypes: [REMOVED_FROM_MERGE_QUEUE_EVENT, HEAD_REF_FORCE_PUSHED_EVENT]) { nodes { __typename ... on RemovedFromMergeQueueEvent { reason createdAt beforeCommit { oid } } ... on HeadRefForcePushedEvent { afterCommit { parents(first: 1) { nodes { oid } } } } } } } } }' \
    --jq '.data.node')"
  queued="$(jq -r '.isInMergeQueue' <<<"$node_json")"
  if [[ $queued == true ]]; then
    echo "::notice::Release pull request #$number is in the merge queue at $head; not rebuilding it. If the queue ejects it, a later run decides it again."
    printf 'rebuild=false\ncircuit-action=hold-waiting-for-main\n' >>"$GITHUB_OUTPUT"
    write_summary "- **Release PR decision:** PR #$number is already in the merge queue at \`${head:0:12}\`; no rebuild."
    return
  fi
  # shellcheck disable=SC2016
  ejections_json="$(jq -c '
    (.timelineItems.nodes // []) as $nodes
    | ([$nodes | to_entries[] | select(.value.__typename == "HeadRefForcePushedEvent") | .key] | max // -1) as $last_fp
    | [$nodes[($last_fp + 1):][]
      | select((.__typename == null or .__typename == "RemovedFromMergeQueueEvent") and .reason != null)
      | {reason: .reason, createdAt: (.createdAt // ""), beforeCommitOid: (.beforeCommit.oid // null), onCurrentHead: true}]
  ' <<<"$node_json")"
  rebuilds_on_base="$(jq -r --arg main "$main_sha" '[(.timelineItems.nodes // [])[] | select(.__typename == "HeadRefForcePushedEvent" and ((.afterCommit.parents.nodes[0].oid // "") | ascii_downcase) == ($main | ascii_downcase))] | length' <<<"$node_json")"
  git fetch -q --no-tags origin "$head"
  base_sha="$(git merge-base "$main_sha" "$head" 2>/dev/null || true)"
  if [[ $mergeable == CONFLICTING ]]; then
    decision_json="$(run_circuit_breaker "$number" "$head" "$base_sha" "$main_sha" CONFLICTING none false "$rebuilds_on_base" "$ejections_json")"
    emit_trip_or_hold "$decision_json"
    if [[ $cb_handled == true ]]; then
      return
    fi
    rebuild "$head" none "" "Release pull request #$number has a merge conflict"
    return
  fi
  git checkout -q --detach "$head"
  git checkout -q "$main_sha" -- scripts
  env -u GH_TOKEN scripts/check-changelog-fragments.sh --check-release "$main_sha" || rc=$?
  git checkout -q -f --detach "$main_sha"
  case "$rc" in
    0)
      if ! git merge-base --is-ancestor "$main_sha" "$head"; then
        ci="$("$here/ci-status.sh" "$head")"
      fi
      if [[ $ci == failure ]]; then
        held="$(node "$here/label-holds.mjs" <<<"$pr")"
        held="${held//%/%25}"
      fi
      if [[ -n $held ]]; then
        echo "::notice::ci-status failed on release pull request #$number; not rebuilding it: ${held//$'\n'/ }"
        printf 'rebuild=false\nheld=true\n' >>"$GITHUB_OUTPUT"
        write_summary "- **Release PR decision:** Held PR #$number after ci-status failure (hold label present)."
        return
      fi
      if [[ $ci == failure ]]; then
        decision_json="$(run_circuit_breaker "$number" "$head" "$base_sha" "$main_sha" "$mergeable" failure false "$rebuilds_on_base" "$ejections_json")"
        emit_trip_or_hold "$decision_json"
        if [[ $cb_handled == true ]]; then
          return
        fi
        rebuild "$head" "$ci" ::warning:: "ci-status failed on release pull request #$number and its base is behind main"
        return
      fi
      echo "Release pull request #$number changes no file main changed since its build base."
      held="$(node "$here/label-holds.mjs" --queue <<<"$pr")"
      held="${held//%/%25}"
      if [[ -n $held ]]; then
        echo "::notice::Release pull request #$number carries a hold label; not queuing it: ${held//$'\n'/ }"
        printf 'held=true\nrebuild=false\n' >>"$GITHUB_OUTPUT"
        write_summary "- **Release PR decision:** Held PR #$number (hold label present); not queuing."
        return
      fi
      if [[ -z $ci ]]; then
        ci="$("$here/ci-status.sh" "$head")"
      fi
      ci_state="$(map_ci_state "$ci")"
      decision_json="$(run_circuit_breaker "$number" "$head" "$base_sha" "$main_sha" "$mergeable" "$ci_state" false "$rebuilds_on_base" "$ejections_json")"
      emit_trip_or_hold "$decision_json"
      if [[ $cb_handled == true ]]; then
        return
      fi
      cb_action="$(jq -r '.action' <<<"$decision_json")"
      cb_detail="$(jq -r '.detail // ""' <<<"$decision_json")"
      if [[ $cb_action == resume || $cb_action == rebuild ]]; then
        rebuild "$head" "$ci" ::notice:: "$cb_detail"
      else
        printf 'rebuild=false\ncircuit-action=%s\n' "$cb_action" >>"$GITHUB_OUTPUT"
        write_summary "- **Release PR decision:** PR #$number is current at \`${head:0:12}\` (circuit action: \`$cb_action\`)."
      fi
      ;;
    1)
      why="Main changed a file release pull request #$number changes since its build base"
      built="$(git show -s --format=%ct "$head")"
      age=$(($(date +%s) - built))
      if [[ $GITHUB_EVENT_NAME != workflow_dispatch ]] && ((age < settle_minutes * 60)); then
        echo "::notice::$why, but it was built $((age / 60)) min ago; the first run after the $settle_minutes min settle window rebuilds it."
        printf 'rebuild=false\ndeferred=true\n' >>"$GITHUB_OUTPUT"
        write_summary "- **Release PR decision:** Deferred rebuild of PR #$number (built $((age / 60)) min ago, inside $settle_minutes min settle window)."
      else
        decision_json="$(run_circuit_breaker "$number" "$head" "$base_sha" "$main_sha" "$mergeable" none true "$rebuilds_on_base" "$ejections_json")"
        emit_trip_or_hold "$decision_json"
        if [[ $cb_handled == true ]]; then
          return
        fi
        rebuild "$head" "" ::warning:: "$why"
      fi
      ;;
    *) return "$rc" ;;
  esac
}

decide "$@"
