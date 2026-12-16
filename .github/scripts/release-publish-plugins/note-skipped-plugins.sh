#!/usr/bin/env bash
set -euo pipefail

: "${GITHUB_REPOSITORY:?}"
: "${SKIPPED:?}"
: "${RUNNER_TEMP:?}"

number="$(gh pr list --repo "$GITHUB_REPOSITORY" --head release/plugins --base main --state open --json number,isCrossRepository --jq '[.[] | select(.isCrossRepository | not)][0].number // empty')"
if [[ -z "$number" ]]; then
  echo "No release pull request is open; the warnings above name the skipped plugins."
  exit 0
fi
read -ra names <<<"$SKIPPED"
formatted="$(printf "\`%s\` " "${names[@]}")"
line="**Not released, a fragment failed validation:** ${formatted}(each stays on \`main\` until fixed)."
body="$RUNNER_TEMP/body.md"
gh pr view "$number" --repo "$GITHUB_REPOSITORY" --json body --jq .body >"$body"
if ! grep -qxF -- "$line" "$body"; then
  printf '\n%s\n' "$line" >>"$body"
  gh pr edit "$number" --repo "$GITHUB_REPOSITORY" --body-file "$body"
fi
