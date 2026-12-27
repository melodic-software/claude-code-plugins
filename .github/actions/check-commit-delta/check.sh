#!/usr/bin/env bash
set -euo pipefail

: "${GITHUB_REPOSITORY:?check-commit-delta: GITHUB_REPOSITORY is required}"
: "${GITHUB_SHA:?check-commit-delta: GITHUB_SHA is required}"
: "${GITHUB_OUTPUT:?check-commit-delta: GITHUB_OUTPUT is required}"
: "${WORKFLOW_FILE:?check-commit-delta: WORKFLOW_FILE is required}"

branch="${TARGET_BRANCH:-main}"
event="${TARGET_EVENT:-schedule}"

if [[ ! "$GITHUB_REPOSITORY" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]]; then
  echo "::error::check-commit-delta: invalid GITHUB_REPOSITORY '${GITHUB_REPOSITORY}'." >&2
  exit 1
fi
if [[ ! "$WORKFLOW_FILE" =~ ^[A-Za-z0-9._-]+\.ya?ml$ ]]; then
  echo "::error::check-commit-delta: invalid workflow filename '${WORKFLOW_FILE}'." >&2
  exit 1
fi
if [[ ! "$branch" =~ ^[A-Za-z0-9._/-]+$ || "$branch" == *".."* ]]; then
  echo "::error::check-commit-delta: invalid branch '${branch}'." >&2
  exit 1
fi
if [[ ! "$event" =~ ^[a-z_]+$ ]]; then
  echo "::error::check-commit-delta: invalid event '${event}'." >&2
  exit 1
fi

endpoint="repos/${GITHUB_REPOSITORY}/actions/workflows/${WORKFLOW_FILE}/runs?branch=${branch}&event=${event}&status=success&per_page=1"
if ! last_sha="$(gh api "$endpoint" --jq '.workflow_runs[0].head_sha // ""')"; then
  last_sha=""
  echo "::warning::check-commit-delta: run lookup failed; running."
fi
last_sha="${last_sha//$'\r'/}"
if [[ -n "$last_sha" && ! "$last_sha" =~ ^[0-9a-f]{40}$ ]]; then
  echo "::warning::check-commit-delta: unexpected head_sha from lookup; running."
  last_sha=""
fi

if [[ -n "$last_sha" && "$last_sha" == "$GITHUB_SHA" ]]; then
  should_run="false"
  echo "::notice::${WORKFLOW_FILE}: ${branch} is unchanged at ${GITHUB_SHA:0:12} since the last passing ${event} run; skipping."
else
  should_run="true"
fi

printf 'should-run=%s\nlast-sha=%s\n' "$should_run" "$last_sha" >>"$GITHUB_OUTPUT"
