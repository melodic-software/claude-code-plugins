#!/usr/bin/env bash
set -euo pipefail

GITHUB_REPOSITORY="${GITHUB_REPOSITORY:-}"
RUNNER_TEMP="${RUNNER_TEMP:-}"
MAIN_SHA="${MAIN_SHA:-}"

branch=release/dependabot-fragments
title="chore(release): changelog fragments for merged Dependabot updates"
refs="repos/$GITHUB_REPOSITORY/git/refs"
want="$(LC_ALL=C sort "$RUNNER_TEMP/fragments.txt")"
number="$(gh pr list --repo "$GITHUB_REPOSITORY" --head "$branch" --base main --state open --json number,isCrossRepository --jq '[.[] | select(.isCrossRepository | not)][0].number // empty')"
if [[ -n "$number" ]] && [[ "$(gh api --paginate "repos/$GITHUB_REPOSITORY/pulls/$number/files" --jq '.[].filename' | LC_ALL=C sort)" == "$want" ]]; then
  echo "Pull request #$number already holds these fragments; leaving it alone."
  exit 0
fi
adds="$RUNNER_TEMP/additions.jsonl"
: >"$adds"
while IFS= read -r path; do
  base64 -w0 "$path" | jq -Rsc --arg path "$path" '{path: $path, contents: .}' >>"$adds"
done <<<"$want"
if gh api "repos/$GITHUB_REPOSITORY/git/ref/heads/$branch" --silent 2>/dev/null; then
  gh api -X PATCH "$refs/heads/$branch" -f sha="$MAIN_SHA" -F force=true --silent
else
  gh api -X POST "$refs" -f ref="refs/heads/$branch" -f sha="$MAIN_SHA" --silent
fi
# shellcheck disable=SC2016 # GraphQL variable, not shell expansion
query='mutation($input: CreateCommitOnBranchInput!) { createCommitOnBranch(input: $input) { commit { oid } } }'
jq -n \
  --arg query "$query" \
  --arg repo "$GITHUB_REPOSITORY" \
  --arg oid "$MAIN_SHA" \
  --arg branch "$branch" \
  --arg headline "$title" \
  --slurpfile additions "$adds" \
  '{
    query: $query,
    variables: {input: {
      branch: {repositoryNameWithOwner: $repo, branchName: $branch},
      expectedHeadOid: $oid,
      message: {headline: $headline},
      fileChanges: {additions: $additions}
    }}
  }' | gh api graphql --input - | jq -er '.data.createCommitOnBranch.commit.oid'
body="$RUNNER_TEMP/body.md"
{
  echo "Adds the changelog fragment for each merged Dependabot update of a plugin in fragment mode ([ADR 0048](https://github.com/$GITHUB_REPOSITORY/blob/main/docs/adr/0048-release-plugins-from-changelog-fragments-through-a-bot-maintained-release-pr.md)). Dependabot pull requests carry no fragment, so their runs need no approval (#5786); \`scripts/dependabot-fragments.sh\` writes it after the merge, and the release pull request releases it."
  echo
  while IFS= read -r path; do echo "- \`$path\`"; done <<<"$want"
  echo
  echo "No linked issue: written by \`.github/workflows/release-generate-dependabot-changelog-fragments.yml\`."
} >"$body"
if [[ -z "$number" ]]; then
  number="$(gh pr create --repo "$GITHUB_REPOSITORY" --base main --head "$branch" --title "$title" --body-file "$body" | grep -o '[0-9]*$')"
else
  gh pr edit "$number" --repo "$GITHUB_REPOSITORY" --body-file "$body"
fi
gh pr merge "$number" --repo "$GITHUB_REPOSITORY" --auto --squash
