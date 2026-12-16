#!/usr/bin/env bash
set -euo pipefail

: "${OUT:?}" "${RELEASE:?}" "${BASE_SHA:?}" "${GITHUB_OUTPUT:?}"

rm -rf "${OUT:?}"
mkdir -p "$OUT"

has_output=false
plan_sha=""
bundle_sha=""

plan=".work/claude-code-changelog/$RELEASE..$RELEASE/ci-plan.json"
if [[ -f "$plan" && ! -L "$plan" ]]; then
  cp "$plan" "$OUT/plan.json"
  sum=$(sha256sum <"$OUT/plan.json")
  plan_sha="${sum%% *}"
  has_output=true
fi

mapfile -t refs < <(git -c core.fsmonitor=false for-each-ref --no-merged "$BASE_SHA" --format='%(refname)' "refs/heads/changelog/*/v$RELEASE")
if ((${#refs[@]})); then
  git -c core.fsmonitor=false bundle create "$OUT/branches.bundle" "^$BASE_SHA" "${refs[@]}"
  sum=$(sha256sum <"$OUT/branches.bundle")
  bundle_sha="${sum%% *}"
  : >"$OUT/staged-diffs.txt"
  for ref in "${refs[@]}"; do
    git -c core.fsmonitor=false log --format=fuller "$BASE_SHA..$ref" >>"$OUT/staged-diffs.txt"
    git -c core.fsmonitor=false diff --no-renames --binary "$BASE_SHA" "$ref" >>"$OUT/staged-diffs.txt"
  done
  has_output=true
fi

{
  echo "has-output=$has_output"
  echo "plan-sha256=$plan_sha"
  echo "bundle-sha256=$bundle_sha"
} >>"$GITHUB_OUTPUT"
