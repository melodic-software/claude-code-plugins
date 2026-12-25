#!/usr/bin/env bash
set -euo pipefail

GITHUB_REPOSITORY="${GITHUB_REPOSITORY:-}"
MAIN_SHA="${MAIN_SHA:-}"
RELEASED="${RELEASED:-}"
RUNNER_TEMP="${RUNNER_TEMP:-}"

refs="repos/$GITHUB_REPOSITORY/git/refs"
stage=release/plugins-next
gh api -X DELETE "$refs/heads/$stage" --silent 2>/dev/null || true
gh api -X POST "$refs" -f ref="refs/heads/$stage" -f sha="$MAIN_SHA" --silent
stage_paths=(plugins .changes)
for optional_dir in docs/contracts docs/conventions; do
  if [[ -d "$optional_dir" ]] || [[ -n "$(git ls-files -- "$optional_dir")" ]]; then
    stage_paths+=("$optional_dir")
  fi
done
if [[ -f .claude-plugin/marketplace.json ]]; then
  stage_paths+=(.claude-plugin/marketplace.json)
fi
git add -A -- "${stage_paths[@]}"
adds="$RUNNER_TEMP/additions.jsonl"
dels="$RUNNER_TEMP/deletions.json"
payload="$RUNNER_TEMP/payload.json"
: >"$adds"
while IFS= read -r -d '' path; do
  git show ":$path" | base64 -w0 | jq -Rsc --arg path "$path" '{path: $path, contents: .}' >>"$adds"
done < <(git diff --cached --no-renames --name-only --diff-filter=AM -z)
git diff --cached --no-renames --name-only --diff-filter=D -z |
  jq -Rs 'split("\u0000") | map(select(length > 0) | {path: .})' >"$dels"
query='mutation($input: CreateCommitOnBranchInput!) { createCommitOnBranch(input: $input) { commit { oid } } }'
jq -n \
  --arg query "$query" \
  --arg repo "$GITHUB_REPOSITORY" \
  --arg oid "$MAIN_SHA" \
  --arg stage "$stage" \
  --arg headline "chore(release): release $RELEASED plugins" \
  --slurpfile additions "$adds" \
  --slurpfile deletions "$dels" \
  '{
    query: $query,
    variables: {input: {
      branch: {repositoryNameWithOwner: $repo, branchName: $stage},
      expectedHeadOid: $oid,
      message: {headline: $headline},
      fileChanges: {additions: $additions, deletions: $deletions[0]}
    }}
  }' >"$payload"
oid="$(gh api graphql --input - <"$payload" | jq -er '.data.createCommitOnBranch.commit.oid')"
if gh api "repos/$GITHUB_REPOSITORY/git/ref/heads/release/plugins" --silent 2>/dev/null; then
  gh api -X PATCH "$refs/heads/release/plugins" -f sha="$oid" -F force=true --silent
else
  gh api -X POST "$refs" -f ref=refs/heads/release/plugins -f sha="$oid" --silent
fi
gh api -X DELETE "$refs/heads/$stage" --silent || echo "::warning::Could not delete $stage; the next run removes it."
echo "Wrote release commit $oid."
