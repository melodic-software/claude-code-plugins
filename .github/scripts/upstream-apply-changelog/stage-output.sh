#!/usr/bin/env bash
set -euo pipefail

: "${OUT:?}" "${RELEASE:?}" "${BASE_SHA:?}" "${TRUSTED:?}" "${GITHUB_OUTPUT:?}" "${ARTIFACT_NAME:?}"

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

mapfile -t refs < <(git -c core.fsmonitor=false -c core.hooksPath=/dev/null for-each-ref --no-merged "$BASE_SHA" --format='%(refname)' "refs/heads/changelog/*/v$RELEASE")
if ((${#refs[@]})); then
  git -c core.fsmonitor=false -c core.hooksPath=/dev/null bundle create "$OUT/branches.bundle" "^$BASE_SHA" "${refs[@]}"
  sum=$(sha256sum <"$OUT/branches.bundle")
  bundle_sha="${sum%% *}"

  tmp_dir=$(mktemp -d)
  trap 'rm -rf -- "$tmp_dir"' EXIT
  tmp_repo="$tmp_dir/inspect.git"
  git init --bare -q "$tmp_repo"
  git -C "$tmp_repo" fetch --quiet --no-tags --depth=1 --update-shallow "$TRUSTED" '+HEAD:refs/trusted/base'
  git -C "$tmp_repo" bundle unbundle "$OUT/branches.bundle" >"$tmp_dir/heads"
  mapfile -t unbundled_shas < <(awk '{ print $1 }' "$tmp_dir/heads")
  if ((${#unbundled_shas[@]} == 0)); then
    echo "::error::stage-output: branches.bundle unbundled zero refs for non-empty changelog branches"
    exit 1
  fi
  : >"$OUT/staged-objects.txt"
  git -C "$tmp_repo" rev-list --objects "${unbundled_shas[@]}" --not "$BASE_SHA" |
    awk '{ print $1 }' |
    git -C "$tmp_repo" cat-file --batch >>"$OUT/staged-objects.txt"
  has_output=true
fi

{
  echo "has-output=$has_output"
  echo "manifest=${ARTIFACT_NAME}|${plan_sha}|${bundle_sha}"
} >>"$GITHUB_OUTPUT"
