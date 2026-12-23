# shellcheck shell=bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/merged-branch-disposition.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

ERR="$TEST_TMPDIR/stderr"
repo="$(mkrepo)" || exit 2
git -C "$repo" branch feat/in-main
git -C "$repo" worktree add -q -b feat/merged "$TEST_TMPDIR/wt" >/dev/null 2>&1
wt="$(physical_dir "$TEST_TMPDIR/wt")"
git -C "$repo" checkout -q -b feat/main-checkout

run() { bash "$SCRIPT" --repo "$repo" "$@" 2>"$ERR"; }

assert_eq "off by default: a branch in a linked worktree is deleted" \
  "$(printf 'delete\tleave_merged_worktree_to_reaper is off')" "$(run --branch feat/merged)"
assert_eq "false: a branch in a linked worktree is deleted" \
  "$(printf 'delete\tleave_merged_worktree_to_reaper is off')" "$(run --branch feat/merged --leave-for-reaper false)"
# shellcheck disable=SC2016 # the literal, unsubstituted placeholder
assert_eq "an unsubstituted placeholder is off" \
  "$(printf 'delete\tleave_merged_worktree_to_reaper is off')" \
  "$(run --branch feat/merged --leave-for-reaper '${user_config.leave_merged_worktree_to_reaper}')"

out=$(run --branch feat/merged --leave-for-reaper yes)
assert_eq "an unknown value is off" "$(printf 'delete\tleave_merged_worktree_to_reaper is off')" "$out"
assert_contains "an unknown value prints a notice" "$(cat "$ERR")" "'yes' is not true or false"

assert_eq "on: a branch checked out in a linked worktree is left for the reaper" \
  "$(printf 'leave\t%s' "$wt")" "$(run --branch feat/merged --leave-for-reaper true)"
assert_eq "on: a branch in no worktree is deleted" \
  "$(printf 'delete\tnot checked out in a linked worktree')" "$(run --branch feat/in-main --leave-for-reaper true)"
assert_eq "on: a branch checked out in the main worktree is deleted" \
  "$(printf 'delete\tnot checked out in a linked worktree')" "$(run --branch feat/main-checkout --leave-for-reaper true)"
assert_eq "on: a branch name that is a prefix of a worktree's branch is not matched" \
  "$(printf 'delete\tnot checked out in a linked worktree')" "$(run --branch feat/merg --leave-for-reaper true)"

assert_eq "on, run from inside the linked worktree: still left" \
  "$(printf 'leave\t%s' "$wt")" "$(bash "$SCRIPT" --repo "$wt" --branch feat/merged --leave-for-reaper true 2>/dev/null)"

out=$(bash "$SCRIPT" --repo "$TEST_TMPDIR/missing" --branch feat/merged --leave-for-reaper true 2>"$ERR")
assert_eq "on, worktrees unreadable: falls back to delete" \
  "$(printf 'delete\tworktree list unreadable')" "$out"
assert_contains "an unreadable worktree list prints a notice" "$(cat "$ERR")" "cannot list worktrees"

bash "$SCRIPT" --leave-for-reaper true >/dev/null 2>&1
assert_exit "a missing --branch is a usage error" 2 "$?"
bash "$SCRIPT" --branch >/dev/null 2>&1
assert_exit "--branch without a value is a usage error" 2 "$?"
bash "$SCRIPT" --branch b --bogus >/dev/null 2>&1
assert_exit "an unknown argument is a usage error" 2 "$?"

[[ $FAILED -eq 0 ]] || exit 1
