#!/usr/bin/env bash
# test-scope: plugins/source-control/skills/pull-request/SKILL.md
# test-scope: plugins/source-control/skills/pull-request/reference/ready-for-review-publish.md

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SKILL="$SKILL_DIR/SKILL.md"
REF="$SKILL_DIR/reference/ready-for-review-publish.md"

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

ref=$(cat "$REF")
contract="$(cat "$SKILL")
$(awk '/^## Action contract$/ {on=1; next} on && /^## / {exit} on' "$REF")"

assert_contains "the ready action contract names the --verify-local flag" "$contract" "ready --verify-local"
assert_contains "the ready action contract names the skip line" "$contract" "skipped (CI covers it)"
assert_contains "the ready reference names the --verify-local flag" "$ref" "ready --verify-local"
assert_contains "the ready reference names the skip line" "$ref" "skipped (CI covers it)"
# shellcheck disable=SC2016 # the literal command text, not an expansion
assert_contains "the ready reference reads the tests line for the PR worktree's HEAD in the resolved repository" "$ref" \
  'review-venue.sh" --head "$(git -C "$PR_TREE" rev-parse HEAD)" --repo "$REPO"'
assert_contains "a CI-covered verify drops only --tests" "$ref" "the venue's \`tests\` line read \`ci\` (above), drop \`--tests\` from the command"
assert_contains "a CI-covered verify still records the gate's result" "$ref" "Record its result with the first"

[[ $FAILED -eq 0 ]] || exit 1
