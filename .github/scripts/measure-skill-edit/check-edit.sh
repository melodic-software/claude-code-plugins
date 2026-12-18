#!/usr/bin/env bash
set -euo pipefail

FILE="${FILE:-}"
WANT="${WANT:-}"
PLUGIN="${PLUGIN:-}"
SKILL="${SKILL:-}"
BASE_SHA="${BASE_SHA:-}"
OUT="${OUT:-}"
GITHUB_STEP_SUMMARY="${GITHUB_STEP_SUMMARY:-}"
GITHUB_OUTPUT="${GITHUB_OUTPUT:-}"

refuse() {
  printf 'gate: scan: %s\n' "$1" >>"$GITHUB_STEP_SUMMARY"
  echo "::error::the edit is refused"
  exit 1
}
if [[ -L "$FILE" ]] || [[ ! -f "$FILE" ]]; then refuse "the proposal artifact holds no proposal.json"; fi
sum=$(sha256sum <"$FILE")
if ! [[ $WANT =~ ^[0-9a-f]{64}$ ]] || [[ "${sum%% *}" != "$WANT" ]]; then
  refuse "proposal.json does not match the SHA-256 the generate-edit job recorded"
fi
tool=.base/.github/scripts/plugin-eval
node "$tool/hill-climb-edit.mjs" apply --root .base --plugin "$PLUGIN" --skill "$SKILL" --proposal "$FILE" ||
  refuse "the edit does not apply to one markdown file of the skill"
git -C .base -c user.name=eval-hill-climb -c user.email=eval-hill-climb@users.noreply.github.com \
  -c core.hooksPath=/dev/null commit --quiet --all --no-verify -m "eval-hill-climb edit"
paths=$(git -C .base diff --no-renames --name-only "$BASE_SHA" HEAD)
if ! reasons=$(printf '%s\n' "$paths" | node "$tool/hill-climb-edit.mjs" check --plugin "$PLUGIN" --skill "$SKILL" 2>&1); then
  refuse "$reasons"
fi
if ! selected=$(printf '%s\n' "$paths" | node "$tool/select-plugins.mjs" --repo .base --base "$BASE_SHA" --head HEAD 2>&1) ||
  [[ "$selected" != "plugins/$PLUGIN" ]]; then
  refuse "select-plugins.mjs refuses the change: ${selected//$'\n'/; }"
fi
mkdir -p "$OUT"
git -C .base diff --no-renames "$BASE_SHA" HEAD >"$OUT/edit.patch"
sum=$(sha256sum <"$OUT/edit.patch")
echo "sha256=${sum%% *}" >>"$GITHUB_OUTPUT"
