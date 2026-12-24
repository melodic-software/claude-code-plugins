#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

GITHUB_REPOSITORY="${GITHUB_REPOSITORY:-}"
MAIN_SHA="${MAIN_SHA:-}"
RELEASED="${RELEASED:-}"
REPORT="${REPORT:-}"
SKIPPED="${SKIPPED:-}"
RUNNER_TEMP="${RUNNER_TEMP:-}"

released_re='^([^:]+): ([^ ]+) -> ([^ ]+) \(([a-z]+)\) from [0-9]+ fragment\(s\): (.*)$'
none_re='^([^:]+): no release; deleted [0-9]+ bump: none fragment\(s\): (.*)$'
code_list() {
  local p out="" ps
  read -ra ps <<<"$1"
  for p in "${ps[@]}"; do out+="${out:+<br>}\`$p\`"; done
  printf '%s' "$out"
}
body="$RUNNER_TEMP/body.md"
# shellcheck disable=SC2016 # backticks in single quotes are Markdown, not command substitution
{
  printf 'No related issue: automated plugin release from .changes/ fragments.\n\n## Summary\n\nReleases %s plugins from the changelog fragments on `main` at %s.\n\n| Plugin | Old | New | Bump | Fragments consumed |\n|---|---|---|---|---|\n' "$RELEASED" "$MAIN_SHA"
  while IFS= read -r line; do
    if [[ "$line" =~ $released_re ]]; then
      printf '| `%s` | %s | %s | %s | %s |\n' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}" "${BASH_REMATCH[4]}" "$(code_list "${BASH_REMATCH[5]}")"
    fi
  done <"$REPORT"
  while IFS= read -r line; do
    if [[ "$line" =~ $none_re ]]; then
      printf '\nDeleted with no release (`bump: none`) for `%s`: %s\n' "${BASH_REMATCH[1]}" "$(code_list "${BASH_REMATCH[2]}")"
    fi
  done <"$REPORT"
  if [[ -n "$SKIPPED" ]]; then
    printf '\n**Not released:** %s. A fragment for each failed validation; it stays on `main` until fixed, and the next release picks it up.\n' "$(code_list "$SKIPPED")"
  fi
  printf '\n## Fix\n\nApplies the consumed `.changes/` fragments to plugin manifests, `CHANGELOG.md` files, and marketplace catalog metadata on `release/plugins`, then deletes those fragments.\n\n## Verification\n\n- Built and validated from `main` at %s.\n- The `release-publish-plugins` workflow queues this pull request itself once `ci-status` is green (when its checks finish, daily, on a fragment push, or by hand with action `merge`). Never use the merge button: the workflow checks it against main'\''s live tip first.\n\n## Related\n\n- [ADR 0048](https://github.com/%s/blob/main/docs/adr/0048-release-plugins-from-changelog-fragments-through-a-bot-maintained-release-pr.md)\n' "$MAIN_SHA" "$GITHUB_REPOSITORY"
} >"$body"
title="chore(release): release $RELEASED plugins"
number="$(gh pr list --repo "$GITHUB_REPOSITORY" --head release/plugins --base main --state open --json number,isCrossRepository --jq '[.[] | select(.isCrossRepository | not)][0].number // empty')"
if [[ -n "$number" ]]; then
  gh pr edit "$number" --repo "$GITHUB_REPOSITORY" --title "$title" --body-file "$body"
  echo "Updated release pull request #$number."
  if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    printf -- '- **Release PR:** Updated #%s (%s).\n' "$number" "\`$title\`" >>"$GITHUB_STEP_SUMMARY"
  fi
else
  created_url="$(gh pr create --repo "$GITHUB_REPOSITORY" --base main --head release/plugins --title "$title" --body-file "$body")"
  if [[ -n "$created_url" ]]; then
    printf '%s\n' "$created_url"
  fi
  if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    printf -- '- **Release PR:** Opened new PR (%s)%s.\n' "\`$title\`" "${created_url:+: $created_url}" >>"$GITHUB_STEP_SUMMARY"
  fi
fi
