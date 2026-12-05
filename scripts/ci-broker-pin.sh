#!/usr/bin/env bash
set -eo pipefail

: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
: "${PR_NUMBER:?PR_NUMBER is required}"
: "${RUNNER_TEMP:?RUNNER_TEMP is required}"

# shellcheck source=/dev/null
declare -F gh_read >/dev/null || . "$RUNNER_TEMP/gh-read.sh"

BROKER_PATHS='.github/actions/resolve-config/package.json
.github/actions/resolve-config/package-lock.json'
pages=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$PR_NUMBER/files?per_page=100" --paginate) || {
  echo "::error::could not read the files of #$PR_NUMBER; re-run this run."
  exit 1
}
files=$(jq -r '.[] | .filename, (.previous_filename // empty)' <<<"$pages")
printf '%s\n' "$pages" >"$RUNNER_TEMP/pr-files.json"
touched=
for path in $BROKER_PATHS; do
  if grep -qxF "$path" <<<"$files"; then touched="$touched $path"; fi
done
if [[ -z "$touched" ]]; then
  echo "No resolve-config dependency file changed."
  exit 0
fi
pr=$(tr -d '\r' <<<"${PR_BODY:-}" | sed -nE 's/^Broker deploy: (melodic-software\/azure-iac#[0-9]+)[[:blank:]]*$/\1/p')
if [[ -z "$pr" ]]; then
  echo "::error::this pull request changes resolve-config's dependencies:$touched. The lanes token broker denies every token while main's differ from its deployed ones. Open the azure-iac pull request that moves the broker to these dependencies, deploy it as this merges, and add a body line 'Broker deploy: melodic-software/azure-iac#<n>' naming it."
  exit 1
fi
echo "Resolve-config dependency change:$touched; paired broker deploy pull request: $pr"
