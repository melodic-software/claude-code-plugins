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

pr=$(sed -nE 's#^(refs/heads/)?gh-readonly-queue/.+/pr-([0-9]+)-[0-9a-f]{40}$#\2#p' <<<"$GITHUB_REF")
[[ -n "$pr" ]] || leave "cannot read a pull request number from the merge-group ref '$GITHUB_REF'"

gh api "repos/$GITHUB_REPOSITORY/pulls/$pr" >"$RUNNER_TEMP/queued-pull.json" || leave "could not read #$pr"
head=$(jq -r '.head.sha // ""' "$RUNNER_TEMP/queued-pull.json") || head=
[[ $head =~ ^[0-9a-f]{40}$ ]] || leave "the head of #$pr is not a commit SHA"

gh api "repos/$GITHUB_REPOSITORY/commits/$head/statuses?per_page=100" >"$RUNNER_TEMP/queued-head-statuses.json" ||
  rm -f "$RUNNER_TEMP/queued-head-statuses.json"

discussion=true
if ! gh api "repos/$GITHUB_REPOSITORY/issues/$pr/comments?per_page=100" --paginate --jq '.[] | @json' >"$RUNNER_TEMP/queued-comments.jsonl" ||
  ! gh api "repos/$GITHUB_REPOSITORY/pulls/$pr/reviews?per_page=100" --paginate --jq '.[] | @json' >"$RUNNER_TEMP/queued-reviews.jsonl"; then
  discussion=false
  : >"$RUNNER_TEMP/queued-comments.jsonl"
  : >"$RUNNER_TEMP/queued-reviews.jsonl"
  echo "::notice::the comments or reviews of #$pr did not read; ci-status judges its lanes App pin."
fi

tracker=null
[[ ! -s "$RULES/tracker.json" ]] || tracker=$(cat "$RULES/tracker.json")
pin_holds=false
[[ ! -s "$RULES/pin-hold" ]] || pin_holds=$(cat "$RULES/pin-hold")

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
  exit 0
fi

while IFS= read -r reason; do
  echo "::error::${reason//%/%25} The lanes do not run for this group."
done <<<"$reasons"
exit 1
