#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=release-breaker.bash
. "$here/release-breaker.bash"

PR_ID="${PR_ID:-}"
PR_NUMBER="${PR_NUMBER:-}"
HEAD_SHA="${HEAD_SHA:-}"
CIRCUIT_ACTION="${CIRCUIT_ACTION:-}"
CIRCUIT_TRIPPED="${CIRCUIT_TRIPPED:-}"

if [[ "$CIRCUIT_TRIPPED" == true || "$CIRCUIT_ACTION" == trip-blocker || "$CIRCUIT_ACTION" == hold-waiting-for-main ]]; then
  echo "::notice::Release circuit breaker blocked queuing release pull request #$PR_NUMBER at $HEAD_SHA (${CIRCUIT_ACTION:-tripped}); not queuing."
  write_summary "- **Queue outcome:** Not queued for PR #$PR_NUMBER (circuit breaker: \`${CIRCUIT_ACTION:-tripped}\`)."
  exit 0
fi

# shellcheck disable=SC2016 # GraphQL variables, not shell expansions
node_json="$(gh api graphql -f id="$PR_ID" \
  -f query='query($id: ID!) { node(id: $id) { ... on PullRequest { isInMergeQueue timelineItems(last: 25, itemTypes: [REMOVED_FROM_MERGE_QUEUE_EVENT, HEAD_REF_FORCE_PUSHED_EVENT]) { nodes { __typename ... on RemovedFromMergeQueueEvent { reason createdAt beforeCommit { oid } } ... on HeadRefForcePushedEvent { createdAt } } } } } }' \
  --jq '.data.node')"
queued="$(jq -r '.isInMergeQueue' <<<"$node_json")"
if [[ "$queued" == true ]]; then
  echo "Release pull request #$PR_NUMBER is already in the merge queue."
  write_summary "- **Queue outcome:** PR #$PR_NUMBER is already in the merge queue."
  exit 0
fi
ejections_json="$(ejections_on_head <<<"$node_json")"
guard_json="$(jq -cn --arg headSha "$HEAD_SHA" --argjson ejections "$ejections_json" \
  '{headSha: $headSha, ejectionsOnHead: $ejections}' |
  run_breaker check-queue-head)"
if [[ "$(jq -r '.allow' <<<"$guard_json")" != true ]]; then
  guard_reason="$(jq -r '.reason // "tripped"' <<<"$guard_json")"
  guard_count="$(jq -r '.actionableEjectionCount // 0' <<<"$guard_json")"
  guard_threshold="$(jq -r '.threshold // 0' <<<"$guard_json")"
  echo "::warning::Release circuit breaker refused re-enqueue for #$PR_NUMBER at $HEAD_SHA ($guard_reason: $guard_count/$guard_threshold ejections)."
  write_summary "- **Queue outcome:** Refused re-enqueue for PR #$PR_NUMBER (\`$guard_reason\`: $guard_count/$guard_threshold ejections)."
  exit 0
fi
ci="$(.github/scripts/release-publish-plugins/ci-status.sh "$HEAD_SHA")"
if [[ "$ci" == pending ]]; then
  echo "::notice::ci-status on release pull request #$PR_NUMBER is pending; a later run queues it."
  write_summary "- **Queue outcome:** Waiting on \`ci-status\` (pending) for PR #$PR_NUMBER."
  exit 0
elif [[ "$ci" != success ]]; then
  echo "::warning::ci-status on release pull request #$PR_NUMBER is $ci; re-run or fix it, then a later run queues it."
  write_summary "- **Queue outcome:** Not queued for PR #$PR_NUMBER (\`ci-status\` is \`$ci\`)."
  exit 0
fi
lines="$(.github/scripts/release-publish-plugins/queue-ahead.sh "$(git rev-parse origin/main)" "$HEAD_SHA")"
queue="$(sed -n 's/^queue=//p' <<<"$lines")"
ahead="$(sed -n 's/^ahead=//p' <<<"$lines")"
if [[ -n "$ahead" ]]; then
  echo "::notice::Not queuing release pull request #$PR_NUMBER at $HEAD_SHA behind ${ahead//$'\n'/; }; a later run decides it again once that lands."
  write_summary "- **Queue outcome:** Deferred PR #$PR_NUMBER behind overlapping queued PR(s): ${ahead//$'\n'/; }."
  exit 0
fi
# shellcheck disable=SC2016 # GraphQL variables, not shell expansions
if [[ -n "$queue" ]]; then
  gh api graphql -f id="$PR_ID" -f head="$HEAD_SHA" \
    -f query='mutation($id: ID!, $head: GitObjectID!) { enqueuePullRequest(input: {pullRequestId: $id, expectedHeadOid: $head}) { mergeQueueEntry { position } } }' \
    --jq '.data.enqueuePullRequest.mergeQueueEntry.position' >/dev/null
  echo "Queued release pull request #$PR_NUMBER at $HEAD_SHA."
  write_summary "- **Queue outcome:** Enqueued PR #$PR_NUMBER at \`${HEAD_SHA:0:12}\`."
else
  gh api graphql -f id="$PR_ID" -f head="$HEAD_SHA" \
    -f query='mutation($id: ID!, $head: GitObjectID!) { mergePullRequest(input: {pullRequestId: $id, expectedHeadOid: $head, mergeMethod: SQUASH}) { pullRequest { number } } }' \
    --jq '.data.mergePullRequest.pullRequest.number' >/dev/null
  if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    echo "merged=true" >>"$GITHUB_OUTPUT"
  fi
  echo "Merged release pull request #$PR_NUMBER at $HEAD_SHA."
  write_summary "- **Queue outcome:** Merged PR #$PR_NUMBER at \`${HEAD_SHA:0:12}\`."
fi
