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
for n in rel touched; do
  git -C "$REPO_REL" worktree add -q --no-track -b "feat/rel-$n" "$ROOT_REL/wt-$n" origin/main >/dev/null 2>&1
  commit_at "$ROOT_REL/wt-$n" "$n.txt" "$n" "$n" "$OLD_TS"
  touch -d "@$OLD_TS" "$ROOT_REL/wt-$n/.git"
  mkdir -p "$ROOT_REL/wt-$n/drafts"
  printf 'scratch\n' >"$ROOT_REL/wt-$n/drafts/build.log"
done
make_release_judge
rel_row() { jq -rs --arg p "$2" '.[] | select(.type == "worktree" and (.path | endswith("/" + $p))) | "\(.verdict) \(.reason) \(.outcome) \(.facts["worktree-reap"].cache // "full")"' "$1"; }
reap_rel() { run_reap --root "$ROOT_REL" "$@"; }
reap_rel --dry-run >/dev/null
CLAUDE_CONFIG_DIR="$CFG" WORKTREE_REVIEW_JUDGE="$JUDGE_REL" WORKTREE_REAP_NOW="$NOW_TS" \
  bash "$SCRIPT_DIR/worktree-review-lane.sh" --cap 5 >/dev/null 2>&1
assert_eq "release: the lane wrote a release verdict for each stranded row" "2" \
  "$(grep -l '"verdict":"release"' "$XDG_STATE_HOME"/worktree-reap/verdicts/*.json | wc -l | tr -d ' ')"
printf 'scratch, rebuilt later\n' >"$ROOT_REL/wt-touched/drafts/build.log"
RUN_REL="$(reap_rel)"
assert_eq "release: a cached review row with a release verdict is checked in full and removed as released" \
  "remove released removed full" "$(rel_row "$RUN_REL" wt-rel)"
assert_dir_absent "release: the released worktree is gone" "$ROOT_REL/wt-rel"
assert_eq "release: a held file changed after the verdict keeps the row in review" \
  "review stranded kept full" "$(rel_row "$RUN_REL" wt-touched)"
assert_dir_exists "release: the worktree held back from its stale release stays on disk" "$ROOT_REL/wt-touched"
assert_eq "release: the consumed verdict file is deleted with the worktree" "1" \
  "$(find "$XDG_STATE_HOME/worktree-reap/verdicts" -name '*.json' | wc -l | tr -d ' ')"
assert_contains "release: the report counts the consumed release" "$(bash "$REAP" --report "$RUN_REL" 2>&1)" "lane releases consumed: 1"

[[ $FAILED -eq 0 ]] || exit 1
