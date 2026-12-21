#!/usr/bin/env bash
set -euo pipefail

RULES="${RULES:-}"
GITHUB_REF="${GITHUB_REF:-}"
GITHUB_REPOSITORY="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
RUNNER_TEMP="${RUNNER_TEMP:?RUNNER_TEMP is required}"

if [[ -z "$RULES" ]] || [[ ! -s "$RULES/merge-holds.mjs" ]]; then
  echo "::notice::the base commit's hold rules did not read; ci-status judges the holds."
  exit 0
fi

# shellcheck source=/dev/null
if ! declare -F api_budget_emit >/dev/null && [[ -s "$RULES/api-budget.bash" ]] && . "$RULES/api-budget.bash"; then
  api_budget_wrap_gh github-token
  trap 'api_budget_emit github-token; api_budget_emit_calls github-token' EXIT
fi

leave() {
  echo "::warning::$1; ci-status judges the holds."
  exit 0
}

merge_group_ref_pattern='^(refs/heads/)?gh-readonly-queue/(.+)/pr-([0-9]+)-[0-9a-f]{40}$'
if [[ ! "$GITHUB_REF" =~ $merge_group_ref_pattern ]]; then
  leave "cannot read a pull request number from the merge-group ref '$GITHUB_REF'"
fi
merge_group_branch="${BASH_REMATCH[2]}"
own_pr="${BASH_REMATCH[3]}"

# shellcheck disable=SC2016 # GraphQL variables, not shell
queue_raw=$(gh api graphql -f query='query($o:String!,$r:String!,$b:String!){repository(owner:$o,name:$r){mergeQueue(branch:$b){entries(first:100){totalCount nodes{position pullRequest{number}}}}}}' \
  -F o="${GITHUB_REPOSITORY%%/*}" -F r="${GITHUB_REPOSITORY#*/}" -F b="$merge_group_branch") || {
  echo "::error::could not read the merge queue of '$merge_group_branch' for #$own_pr; failing closed."
  exit 1
}
queue_entries=$(jq -r --argjson own "$own_pr" '
  if ((.errors // []) | length) != 0 then error("graphql errors") else . end
  | .data.repository.mergeQueue.entries
  | select(type == "object"
      and (.totalCount | type) == "number" and ((.totalCount | floor) == .totalCount) and (.totalCount >= 0)
      and (.nodes | type) == "array"
      and .totalCount == (.nodes | length)
      and all(.nodes[]; type == "object"
        and (.position | type) == "number" and ((.position | floor) == .position) and (.position >= 1)
        and (.pullRequest | type) == "object"
        and (.pullRequest.number | type) == "number" and ((.pullRequest.number | floor) == .pullRequest.number) and (.pullRequest.number >= 1)))
  | .nodes as $entries
  | [$entries[] | select(.pullRequest.number == $own)]
  | select(length == 1)
  | .[0].position as $own_pos
  | [$entries[] | select(.position <= $own_pos)] | sort_by([.position, .pullRequest.number])
  | .[] | "\(.position)\t\(.pullRequest.number)\t\($own_pos)"
' <<<"$queue_raw" 2>/dev/null) || queue_entries=""
if [[ -z "$queue_entries" ]]; then
  echo "::error::could not validate the merge queue of '$merge_group_branch' for #$own_pr (queue unreadable, truncated, malformed, or #$own_pr not uniquely present); failing closed."
  exit 1
fi

tracker=null
[[ ! -s "$RULES/tracker.json" ]] || tracker=$(cat "$RULES/tracker.json")
pin_holds=false
[[ ! -s "$RULES/pin-hold" ]] || pin_holds=$(cat "$RULES/pin-hold")

while IFS=$'\t' read -r pos pr own_pos; do
  [[ -n "$pr" ]] || continue
  if ! gh api "repos/$GITHUB_REPOSITORY/pulls/$pr" >"$RUNNER_TEMP/queued-pull.json"; then
    if [[ "$pr" == "$own_pr" ]]; then
      leave "could not read #$pr"
    fi
    echo "::error::could not read upstream queued PR #$pr at merge-queue position $pos (ahead of #$own_pr at position $own_pos); failing closed."
    exit 1
  fi
  head=$(jq -r '.head.sha // ""' "$RUNNER_TEMP/queued-pull.json") || head=
  if [[ ! $head =~ ^[0-9a-f]{40}$ ]]; then
    if [[ "$pr" == "$own_pr" ]]; then
      leave "the head of #$pr is not a commit SHA"
    fi
    echo "::error::the head of upstream queued PR #$pr at merge-queue position $pos (ahead of #$own_pr at position $own_pos) is not a commit SHA; failing closed."
    exit 1
  fi

  if [[ "$pr" == "$own_pr" ]]; then
    gh api "repos/$GITHUB_REPOSITORY/commits/$head/statuses?per_page=100" >"$RUNNER_TEMP/queued-head-statuses.json" ||
      rm -f "$RUNNER_TEMP/queued-head-statuses.json"
  fi

  discussion=true
  if ! gh api "repos/$GITHUB_REPOSITORY/issues/$pr/comments?per_page=100" --paginate --jq '.[] | @json' >"$RUNNER_TEMP/queued-comments.jsonl" ||
    ! gh api "repos/$GITHUB_REPOSITORY/pulls/$pr/reviews?per_page=100" --paginate --jq '.[] | @json' >"$RUNNER_TEMP/queued-reviews.jsonl"; then
    discussion=false
    : >"$RUNNER_TEMP/queued-comments.jsonl"
    : >"$RUNNER_TEMP/queued-reviews.jsonl"
    echo "::notice::the comments or reviews of #$pr did not read; ci-status judges its lanes App pin."
  fi

  jq -n --slurpfile pull "$RUNNER_TEMP/queued-pull.json" --argjson tracker "$tracker" --arg pinHolds "$pin_holds" \
    --arg appId "${LANES_APP_SENDER_ID:-}" --arg enabled "${AUTOMATION_LANES_ENABLED:-}" --arg repoEnabled "${AUTOMATION_LANES_REPO_ENABLED:-}" \
    --argjson discussion "$discussion" --slurpfile comments "$RUNNER_TEMP/queued-comments.jsonl" --slurpfile reviews "$RUNNER_TEMP/queued-reviews.jsonl" \
    '{pull: $pull[0], tracker: $tracker, pinHolds: $pinHolds, lanes: {appId: $appId, enabled: $enabled, repoEnabled: $repoEnabled}}
      + if $discussion then {comments: $comments, reviews: $reviews} else {} end' \
    >"$RUNNER_TEMP/queue-holds.json" || leave "the reads of #$pr do not parse"

  # shellcheck disable=SC2016 # JavaScript, not shell
  reasons=$(node --input-type=module -e 'import { execFileSync } from "node:child_process";
    import { readFileSync } from "node:fs";
    import { pathToFileURL } from "node:url";
    const { queueHolds, queuedPinHold } = await import(pathToFileURL(process.argv[2]).href);
    const input = JSON.parse(readFileSync(process.argv[1], "utf8"));
    const github = async (method, path, body) =>
      JSON.parse(execFileSync("gh", ["api", "graphql", "-f", `query=${body.query}`, "-f", `id=${body.variables.id}`], { encoding: "utf8" }));
    const notes = [];
    const pin = typeof queuedPinHold === "function" ? await queuedPinHold({ ...input, appId: input.lanes.appId, notes }, github) : null;
    for (const note of notes) console.error(note.replaceAll(/[\r\n]/g, " "));
    for (const reason of [...queueHolds(input), pin].filter(Boolean)) console.log(reason.replaceAll(/[\r\n]/g, " "));' \
    "$RUNNER_TEMP/queue-holds.json" "$RULES/merge-holds.mjs") || leave "the base commit's merge-holds.mjs could not judge #$pr"

  if [[ -z "$reasons" ]]; then
    echo "#$pr: no hold label, kill switch or lanes App pin holds it before the lanes."
    continue
  fi

  prefix=""
  if [[ "$pr" != "$own_pr" ]]; then
    prefix="[merge-queue position $pos, upstream of #$own_pr at position $own_pos] "
  fi
  while IFS= read -r reason; do
    echo "::error::${prefix}${reason//%/%25} The lanes do not run for this group."
  done <<<"$reasons"
  exit 1
done <<<"$queue_entries"
exit 0
