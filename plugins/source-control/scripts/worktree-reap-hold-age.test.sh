#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
make_hold_repo
ROOT_AGE="$TEST_TMPDIR/root-age"
mkdir -p "$ROOT_AGE"
for n in aged recent; do
  wt="$ROOT_AGE/wt-$n"
  git -C "$REPO_HOLD" worktree add -q -b "feat/age-$n" "$wt" origin/main >/dev/null 2>&1
  commit_at "$wt" "$n.txt" "$n" "$n" "$OLD_TS"
  {
    git -C "$wt" push -q -u origin "feat/age-$n"
    git -C "$wt" push -q origin "HEAD:refs/heads/keep-age-$n"
    git -C "$REPO_HOLD" push -q origin --delete "feat/age-$n"
  } >/dev/null 2>&1
  touch -d "@$OLD_TS" "$wt/.git"
done
mkdir -p "$ROOT_AGE/wt-aged/drafts" "$ROOT_AGE/wt-recent/drafts"
printf 'aged plan\n' >"$ROOT_AGE/wt-aged/drafts/PLAN.md"
printf 'recent plan\n' >"$ROOT_AGE/wt-recent/drafts/PLAN.md"
reap_age() {
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$AGE_NOW" \
    CLAUDE_PLUGIN_OPTION_WORKTREE_RECOVERY_MAX_ARCHIVE_MIB=2 CLAUDE_PLUGIN_OPTION_WORKTREE_RECOVERY_MIN_FREE_PERCENT=1 \
    bash "$REAP" --root "$ROOT_AGE" --no-log --no-pr-proof --no-cache "$@" >/dev/null 2>&1
  latest_run
}
AGE_NOW=$(($(date +%s) + 13 * 86400))
assert_eq "age: a held file newer than default worktree_stale_days (14) keeps the worktree" \
  "review held-files kept" "$(row "$(reap_age --dry-run)" /wt-recent)"
AGE_NOW=$(($(date +%s) + 20 * 86400))
assert_eq "age: an explicit worktree_held_release_days overrides worktree_stale_days" \
  "review held-files kept" "$(row "$(CLAUDE_PLUGIN_OPTION_WORKTREE_HELD_RELEASE_DAYS=30 reap_age --dry-run)" /wt-recent)"
AGE_NOW=$(($(date +%s) + 8 * 86400))
assert_eq "age: with worktree_held_release_days unset, changing worktree_stale_days changes the release age" \
  "remove aged would-remove" "$(row "$(CLAUDE_PLUGIN_OPTION_WORKTREE_STALE_DAYS=7 reap_age --dry-run)" /wt-recent)"
printf 'recent plan, edited\n' >"$ROOT_AGE/wt-recent/drafts/PLAN.md"
AGE_NOW=$(($(date +%s) + 31 * 86400))
RUN_AGE_DRY="$(reap_age --dry-run)"
assert_eq "age: held files all older than 14 days make the worktree a removal" \
  "remove aged would-remove" "$(row "$RUN_AGE_DRY" /wt-aged)"
assert_eq "age: a dry run writes no recovery ref" "" "$(git -C "$REPO_HOLD" for-each-ref --format=x 'refs/reaped/2026*' 'refs/reaped/2027*')"

[[ $FAILED -eq 0 ]] || exit 1
