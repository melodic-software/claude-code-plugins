#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/lib/worktree-age.sh
# test-scope: plugins/source-control/scripts/worktree-reap-test-fixtures.sh
# test-scope: plugins/source-control/scripts/test-helpers.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
# shellcheck source=lib/worktree-age.sh
source "$SCRIPT_DIR/lib/worktree-age.sh"

set_reflog_ts() {
  local wt="$1" ts="$2" gd hd
  gd="$(git -C "$wt" rev-parse --absolute-git-dir)"
  hd="$(git -C "$wt" rev-parse HEAD)"
  mkdir -p "$gd/logs"
  printf '0000000000000000000000000000000000000000 %s Test <t@t.t> %s +0000\tcheckout: moving\n' "$hd" "$ts" >"$gd/logs/HEAD"
}

NOW_BASE=$(date +%s)
AGE_OLD=$((NOW_BASE - 20 * 86400))

IFS=$'\t' read -r REPO_AGE _ORG_AGE < <(mkrepo_with_origin) || exit 2
WT_OLD="$TEST_TMPDIR/wt-old"
git -C "$REPO_AGE" worktree add -q -b feat/old "$WT_OLD" origin/main >/dev/null 2>&1
commit_at "$WT_OLD" a.txt a a "$AGE_OLD"
find -P "$WT_OLD" -exec touch -d "@$AGE_OLD" {} +
set_reflog_ts "$WT_OLD" "$AGE_OLD"
EP_OLD="$(worktree_last_touch_epoch "$WT_OLD")"

assert_eq "age: a freshness cutoff older than the reflog and commit keeps the exact epoch" "$EP_OLD" \
  "$(worktree_last_touch_epoch "$WT_OLD" "" $((AGE_OLD + 1)))"
touch -d "@$NOW_BASE" "$WT_OLD/a.txt"
assert_eq "age: a file newer than the cutoff counts when the reflog and commit are older" "$NOW_BASE" \
  "$(worktree_last_touch_epoch "$WT_OLD" "" $((NOW_BASE - 86400)))"
touch -d "@$AGE_OLD" "$WT_OLD/a.txt"
set_reflog_ts "$WT_OLD" "$((NOW_BASE - 3600))"
assert_eq "age: a reflog newer than the cutoff is age 0 whatever the files say" "0" \
  "$(worktree_age_days "$(worktree_last_touch_epoch "$WT_OLD" "" $((NOW_BASE - 86400)))" "$NOW_BASE")"

[[ $FAILED -eq 0 ]] || exit 1
