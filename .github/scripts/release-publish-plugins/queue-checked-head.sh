#!/usr/bin/env bash
set -euo pipefail

PR_ID="${PR_ID:-}"
PR_NUMBER="${PR_NUMBER:-}"
HEAD_SHA="${HEAD_SHA:-}"

# shellcheck disable=SC2016 # GraphQL variables, not shell expansions
queued="$(gh api graphql -f id="$PR_ID" \
  -f query='query($id: ID!) { node(id: $id) { ... on PullRequest { isInMergeQueue } } }' \
  --jq '.data.node.isInMergeQueue')"
if [[ "$queued" == true ]]; then
  echo "Release pull request #$PR_NUMBER is already in the merge queue."
  exit 0
fi
ci="$(.github/scripts/release-publish-plugins/ci-status.sh "$HEAD_SHA")"
if [[ "$ci" == pending ]]; then
  echo "::notice::ci-status on release pull request #$PR_NUMBER is pending; a later run queues it."
  exit 0
elif [[ "$ci" != success ]]; then
  echo "::warning::ci-status on release pull request #$PR_NUMBER is $ci; re-run or fix it, then a later run queues it."
  exit 0
fi
lines="$(.github/scripts/release-publish-plugins/queue-ahead.sh "$(git rev-parse origin/main)" "$HEAD_SHA")"
queue="$(sed -n 's/^queue=//p' <<<"$lines")"
ahead="$(sed -n 's/^ahead=//p' <<<"$lines")"
if [[ -n "$ahead" ]]; then
  echo "::notice::Not queuing release pull request #$PR_NUMBER at $HEAD_SHA behind ${ahead//$'\n'/; }; a later run decides it again once that lands."
  exit 0
fi
# shellcheck disable=SC2016 # GraphQL variables, not shell expansions
if [[ -n "$queue" ]]; then
  gh api graphql -f id="$PR_ID" -f head="$HEAD_SHA" \
    -f query='mutation($id: ID!, $head: GitObjectID!) { enqueuePullRequest(input: {pullRequestId: $id, expectedHeadOid: $head}) { mergeQueueEntry { position } } }' \
    --jq '.data.enqueuePullRequest.mergeQueueEntry.position' >/dev/null
  echo "Queued release pull request #$PR_NUMBER at $HEAD_SHA."
else
  gh api graphql -f id="$PR_ID" -f head="$HEAD_SHA" \
    -f query='mutation($id: ID!, $head: GitObjectID!) { mergePullRequest(input: {pullRequestId: $id, expectedHeadOid: $head, mergeMethod: SQUASH}) { pullRequest { number } } }' \
    --jq '.data.mergePullRequest.pullRequest.number' >/dev/null
  echo "Merged release pull request #$PR_NUMBER at $HEAD_SHA."
fi
