#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh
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
for n in rel touched edited; do
  git -C "$REPO_REL" worktree add -q --no-track -b "feat/rel-$n" "$ROOT_REL/wt-$n" origin/main >/dev/null 2>&1
  commit_at "$ROOT_REL/wt-$n" "$n.txt" "$n" "$n" "$OLD_TS"
  touch -d "@$OLD_TS" "$ROOT_REL/wt-$n/.git"
  mkdir -p "$ROOT_REL/wt-$n/drafts"
  printf 'scratch\n' >"$ROOT_REL/wt-$n/drafts/build.log"
done
REL_HEAD="$(git -C "$ROOT_REL/wt-rel" rev-parse HEAD)"
make_release_judge
rel_row() { jq -rs --arg p "$2" '.[] | select(.type == "worktree" and (.path | endswith("/" + $p))) | "\(.verdict) \(.reason) \(.outcome) \(.facts["worktree-reap"].cache // "full")"' "$1"; }
reap_rel() { run_reap --root "$ROOT_REL" "$@"; }
reap_rel --dry-run >/dev/null
RUN_REL0="$(reap_rel --dry-run)"
assert_eq "release: before any verdict a stranded row is review, from the cache on a second run" \
  "review stranded kept hit" "$(rel_row "$RUN_REL0" wt-rel)"
CLAUDE_CONFIG_DIR="$CFG" WORKTREE_REVIEW_JUDGE="$JUDGE_REL" WORKTREE_REAP_NOW="$NOW_TS" \
  bash "$SCRIPT_DIR/worktree-review-lane.sh" --cap 5 >/dev/null 2>&1
assert_eq "release: the lane wrote a release verdict for each stranded row" "3" \
  "$(grep -l '"verdict":"release"' "$XDG_STATE_HOME"/worktree-reap/verdicts/*.json | wc -l | tr -d ' ')"
printf 'scratch, rebuilt later\n' >"$ROOT_REL/wt-touched/drafts/build.log"
printf 'edited\n' >>"$ROOT_REL/wt-edited/edited.txt"
RUN_REL="$(reap_rel)"
assert_eq "release: a cached review row with a release verdict is checked in full and removed as released" \
  "remove released removed full" "$(rel_row "$RUN_REL" wt-rel)"
assert_dir_absent "release: the released worktree is gone" "$ROOT_REL/wt-rel"
assert_eq "release: the removal wrote the recovery ref at the released HEAD" "$REL_HEAD" \
  "$(git -C "$REPO_REL" rev-parse -q --verify "$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-rel"))) | .facts["worktree-reap"].recovery_ref' "$RUN_REL")")"
assert_eq "release: a held file changed after the verdict keeps the row in review" \
  "review stranded kept full" "$(rel_row "$RUN_REL" wt-touched)"
assert_eq "release: a tracked edit after the verdict keeps the row in review" \
  "review stranded kept full" "$(rel_row "$RUN_REL" wt-edited)"
assert_dir_exists "release: the worktree held back from its stale release stays on disk" "$ROOT_REL/wt-touched"
assert_eq "release: the consumed verdict file is deleted with the worktree" "2" \
  "$(find "$XDG_STATE_HOME/worktree-reap/verdicts" -name '*.json' | wc -l | tr -d ' ')"
assert_contains "release: the report counts the consumed release" "$(bash "$REAP" --report "$RUN_REL" 2>&1)" "lane releases consumed: 1"

git -C "$ROOT_REL/wt-edited" restore edited.txt
mkdir -p "$ROOT_REL/wt-edited/node_modules"
printf 'dep\n' >"$ROOT_REL/wt-edited/node_modules/dep.js"
RUN_DIRTY="$(reap_rel --dry-run --no-cache)"
assert_eq "release: a matching release on a stranded row with an untracked file still leaves it in review" "review stranded kept yes" \
  "$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-edited"))) | "\(.verdict) \(.reason) \(.outcome) \(.facts["worktree-reap"].release)"' "$RUN_DIRTY")"

[[ $FAILED -eq 0 ]] || exit 1
