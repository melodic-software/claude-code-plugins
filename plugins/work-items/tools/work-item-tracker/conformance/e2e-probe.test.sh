#!/usr/bin/env bash
# test-scope: plugins/work-items/tools/work-item-tracker/adapters/github/capabilities.json plugins/work-items/tools/work-item-tracker/adapters/github/claim.sh
# test-scope: plugins/work-items/tools/work-item-tracker/adapters/github/create-item.sh plugins/work-items/tools/work-item-tracker/adapters/github/renew-lease.sh
# shellcheck disable=SC2154  # FAILED/CASE_NUM initialized by the sourced lib
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
S="$SCRIPT_DIR/e2e-probe.sh"
source "$SCRIPT_DIR/../tests/lib.sh"
# shellcheck source=plugins/work-items/lib/gh-seam-test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/gh-seam-test-helpers.sh"

out="$(bash "$S" --help 2>/dev/null)"
assert_eq "--help exit 0" "0" "$?"
assert_contains "--help mentions lifecycle" "$out" "lifecycle"

bash "$S" --nope >/dev/null 2>&1
assert_eq "unknown flag → usage exit 2" "2" "$?"

SRC="$(cat "$S")"
WAYFIND_PREFIX="wayfind:"
assert_contains "probe creates wayfind: research (space)" "$SRC" "${WAYFIND_PREFIX} research"
assert_contains "probe creates wayfind: task (space)" "$SRC" "${WAYFIND_PREFIX} task"
assert_not_contains "probe never regresses to wayfind:research (no space)" "$SRC" "${WAYFIND_PREFIX}research"
assert_not_contains "probe never regresses to wayfind:task (no space)" "$SRC" "${WAYFIND_PREFIX}task"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
held="$(WIT_CONFORMANCE_GITHUB_REPO=owner/repo run_under_gh_cool_down "$TMP/cool" bash "$S" 2>&1 >/dev/null)"
assert_eq "a live GitHub cool-down fails the probe" "1" "$?"
assert_contains "a live GitHub cool-down: the probe's first gh request is held" "${held%%$'\n'*}" "gh-reads: GitHub rate limit cool-down"
assert_eq "a live GitHub cool-down: every gh request goes through lib/gh.sh and none is sent" "" \
  "$(grep -vxF -e --version "$TMP/cool/gh-called")"

[[ $FAILED -eq 0 ]] || exit 1
