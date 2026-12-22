#!/usr/bin/env bash
set -euo pipefail

GITHUB_REPOSITORY="${GITHUB_REPOSITORY:-}"
RUNNER_TEMP="${RUNNER_TEMP:-}"
MAIN_SHA="${MAIN_SHA:-}"

branch=release/dependabot-fragments
title="chore(release): changelog fragments for merged Dependabot updates"
refs="repos/$GITHUB_REPOSITORY/git/refs"
owner="${GITHUB_REPOSITORY%%/*}"
repo="${GITHUB_REPOSITORY#*/}"
want="$(LC_ALL=C sort "$RUNNER_TEMP/fragments.txt")"

# shellcheck disable=SC2016 # GraphQL variable names, not shell expansions
merge_queue_query='query($owner: String!, $repo: String!, $headRefName: String!) {
  repository(owner: $owner, name: $repo) {
    pullRequests(headRefName: $headRefName, states: [OPEN], first: 10) {
      nodes {
        number
        url
        isInMergeQueue
        headRepositoryOwner { login }
        timelineItems(last: 1, itemTypes: [ADDED_TO_MERGE_QUEUE_EVENT, REMOVED_FROM_MERGE_QUEUE_EVENT]) {
          nodes { __typename }
        }
      }
    }
  }
}'
if mq_json="$(gh api graphql -f query="$merge_queue_query" -f owner="$owner" -f repo="$repo" -f headRefName="$branch" 2>/dev/null)"; then
  queued_prs="$(jq -r --arg owner "$owner" '
    [.data.repository.pullRequests.nodes[]? | select(
      (.headRepositoryOwner.login == $owner) and
      ((.isInMergeQueue == true) or (((.timelineItems.nodes // []) | if length > 0 then .[-1].__typename else "" end) == "AddedToMergeQueueEvent"))
    ) | "#\(.number) (\(.url))"] | join(", ")
  ' <<<"$mq_json")"
  if [[ -n "$queued_prs" ]]; then
    msg="Skipping Dependabot changelog fragment update for $GITHUB_REPOSITORY: $queued_prs on $branch is currently in the merge queue. The next push or scheduled run will reconcile any remaining fragments after it merges."
    echo "$msg"
    if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
      printf '%s\n' "$msg" >>"$GITHUB_STEP_SUMMARY"
    fi
    exit 0
  fi
else
  echo "::warning::Could not read the merge-queue state of $GITHUB_REPOSITORY:$branch; continuing."
fi

number="$(gh pr list --repo "$GITHUB_REPOSITORY" --head "$branch" --base main --state open --json number,isCrossRepository --jq '[.[] | select(.isCrossRepository | not)][0].number // empty')"
if [[ -n "$number" ]]; then
  current_files="$(gh api --paginate "repos/$GITHUB_REPOSITORY/pulls/$number/files" --jq '.[].filename' | LC_ALL=C sort)"
  if [[ "$current_files" == "$want" ]]; then
    auto_merge="$(gh pr view "$number" --repo "$GITHUB_REPOSITORY" --json autoMergeRequest --jq '.autoMergeRequest != null')"
    if [[ "$auto_merge" == "true" ]]; then
      echo "Pull request #$number already holds these fragments; leaving it alone."
    else
      echo "Pull request #$number already holds these fragments; arming auto-merge."
      gh pr merge "$number" --repo "$GITHUB_REPOSITORY" --auto --squash
    fi
    exit 0
  fi
fi
base_tree="$(gh api "repos/$GITHUB_REPOSITORY/git/commits/$MAIN_SHA" | jq -er '.tree.sha')"
entries="$RUNNER_TEMP/tree-entries.jsonl"
: >"$entries"
while IFS= read -r path; do
  [[ -n "$path" ]] || continue
  jq -Rs --arg path "$path" '{path: $path, mode: "100644", type: "blob", content: .}' "$path" >>"$entries"
done <<<"$want"
tree_sha="$(jq -n --arg base_tree "$base_tree" --slurpfile tree "$entries" \
  '{base_tree: $base_tree, tree: $tree}' |
  gh api -X POST "repos/$GITHUB_REPOSITORY/git/trees" --input - |
  jq -er '.sha')"
commit_sha="$(jq -n --arg message "$title" --arg tree "$tree_sha" --arg parent "$MAIN_SHA" \
  '{message: $message, tree: $tree, parents: [$parent]}' |
  gh api -X POST "repos/$GITHUB_REPOSITORY/git/commits" --input - |
  jq -er '.sha')"
echo "$commit_sha"
if gh api "repos/$GITHUB_REPOSITORY/git/ref/heads/$branch" --silent 2>/dev/null; then
  patch_err="$RUNNER_TEMP/patch-ref.err"
  if ! gh api -X PATCH "$refs/heads/$branch" -f sha="$commit_sha" -F force=true --silent 2>"$patch_err"; then
    if grep -qiE 'added to a merge queue|queued for merging cannot be updated' "$patch_err"; then
      msg="Skipping Dependabot changelog fragment update for $GITHUB_REPOSITORY: $branch entered the merge queue before ref update. The next push or scheduled run will reconcile any remaining fragments after it merges."
      echo "$msg"
      if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
        printf '%s\n' "$msg" >>"$GITHUB_STEP_SUMMARY"
      fi
      exit 0
    fi
    cat "$patch_err" >&2
    exit 1
  fi
else
  gh api -X POST "$refs" -f ref="refs/heads/$branch" -f sha="$commit_sha" --silent
fi
body="$RUNNER_TEMP/body.md"
{
  echo "Adds the changelog fragment for each merged Dependabot update of a plugin in fragment mode ([ADR 0048](https://github.com/$GITHUB_REPOSITORY/blob/main/docs/adr/0048-release-plugins-from-changelog-fragments-through-a-bot-maintained-release-pr.md)). Dependabot pull requests carry no fragment, so their runs need no approval (#5786); \`scripts/dependabot-fragments.sh\` writes it after the merge, and the release pull request releases it."
  echo
  while IFS= read -r path; do
    [[ -n "$path" ]] || continue
    echo "- \`$path\`"
  done <<<"$want"
  echo
  echo "No linked issue: written by \`.github/workflows/release-generate-dependabot-changelog-fragments.yml\`."
} >"$body"
if [[ -z "$number" ]]; then
  number="$(gh pr create --repo "$GITHUB_REPOSITORY" --base main --head "$branch" --title "$title" --body-file "$body" | grep -o '[0-9]*$')"
else
  gh pr edit "$number" --repo "$GITHUB_REPOSITORY" --body-file "$body"
fi
gh pr merge "$number" --repo "$GITHUB_REPOSITORY" --auto --squash
