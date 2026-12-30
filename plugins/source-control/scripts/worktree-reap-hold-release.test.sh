#!/usr/bin/env bash
# test-scope: plugins/source-control/lefthook/lib/automation-conventions-query.jq
# test-scope: plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/worktree-reap-engine.sh plugins/source-control/scripts/worktree-reap-plugin-records.sh plugins/source-control/scripts/lib/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
IFS=$'\t' read -r REPO_REL _ORIGIN_REL < <(mkrepo_with_origin) || exit 2
printf 'drafts/\n' >"$REPO_REL/.gitignore"
git -C "$REPO_REL" add .gitignore
GIT_AUTHOR_DATE="@$OLD_TS +0000" GIT_COMMITTER_DATE="@$OLD_TS +0000" git -C "$REPO_REL" commit -qm ignore
git -C "$REPO_REL" push -q origin main >/dev/null 2>&1
ROOT_REL="$TEST_TMPDIR/root-rel"
mkdir -p "$ROOT_REL"
git -C "$REPO_REL" worktree add -q --no-track -b feat/rel "$ROOT_REL/wt-rel" origin/main >/dev/null 2>&1
commit_at "$ROOT_REL/wt-rel" rel.txt rel rel "$OLD_TS"
touch -d "@$OLD_TS" "$ROOT_REL/wt-rel/.git"
mkdir -p "$ROOT_REL/wt-rel/drafts"
printf 'scratch\n' >"$ROOT_REL/wt-rel/drafts/build.log"
make_release_judge
run_reap --root "$ROOT_REL" --dry-run >/dev/null
CLAUDE_CONFIG_DIR="$CFG" WORKTREE_REVIEW_JUDGE="$JUDGE_REL" WORKTREE_REAP_NOW="$NOW_TS" \
  bash "$SCRIPT_DIR/worktree-review-lane.sh" --cap 5 >/dev/null 2>&1
assert_eq "release: the lane wrote a release verdict for the stranded row" "1" \
  "$(grep -l '"verdict":"release"' "$XDG_STATE_HOME"/worktree-reap/verdicts/*.json | wc -l | tr -d ' ')"
assert_eq "release: the reap accepts the verdict that the lane wrote" "remove released removed" \
  "$(row "$(run_reap --root "$ROOT_REL")" /wt-rel)"

[[ $FAILED -eq 0 ]] || exit 1
