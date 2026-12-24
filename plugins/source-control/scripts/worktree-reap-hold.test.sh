#!/usr/bin/env bash
# test-scope: plugins/source-control/lefthook/lib/automation-conventions-query.jq
# test-scope: plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/worktree-reap-engine.sh plugins/source-control/scripts/worktree-reap-plugin-records.sh plugins/source-control/scripts/lib/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
make_hold_repo
ROOT_HOLD="$TEST_TMPDIR/root-hold"
mkdir -p "$ROOT_HOLD"
for n in plan dotwork bigdotwork bigdist; do
  wt="$ROOT_HOLD/wt-$n"
  git -C "$REPO_HOLD" worktree add -q -b "feat/hold-$n" "$wt" origin/main >/dev/null 2>&1
  commit_at "$wt" "$n.txt" "$n" "$n" "$OLD_TS"
  {
    git -C "$wt" push -q -u origin "feat/hold-$n"
    git -C "$wt" push -q origin "HEAD:refs/heads/keep-hold-$n"
    git -C "$REPO_HOLD" push -q origin --delete "feat/hold-$n"
  } >/dev/null 2>&1
  touch -d "@$OLD_TS" "$wt/.git"
done
mkdir -p "$ROOT_HOLD/wt-plan/drafts" "$ROOT_HOLD/wt-dotwork/.work" "$ROOT_HOLD/wt-bigdotwork/.work" "$ROOT_HOLD/wt-bigdist/.work" "$ROOT_HOLD/wt-bigdist/dist"
printf 'plan\n' >"$ROOT_HOLD/wt-plan/drafts/PLAN.md"
printf 'dotwork plan\n' | tee "$ROOT_HOLD/wt-dotwork/.work/PLAN.md" >"$ROOT_HOLD/wt-bigdist/.work/PLAN.md"
head -c 3000000 /dev/urandom | tee "$ROOT_HOLD/wt-bigdotwork/.work/blob.bin" >"$ROOT_HOLD/wt-bigdist/dist/app.bin"

RUN_HOLD="$(CLAUDE_PLUGIN_OPTION_WORKTREE_RECOVERY_MAX_ARCHIVE_MIB=2 run_reap --root "$ROOT_HOLD" --no-cache)"
recovered() {
  tar -xzOf "$(jq -rs --arg p "$1" '.[] | select(.type == "worktree" and (.path | endswith("/" + $p))) | .facts["worktree-reap"].recovery_archive' "$RUN_HOLD")" .work/PLAN.md 2>/dev/null
}
assert_eq "hold: a plan written outside .work keeps the worktree" "review held-files kept" "$(row "$RUN_HOLD" /wt-plan)"
assert_dir_exists "hold: that worktree stays on disk" "$ROOT_HOLD/wt-plan"
assert_eq "hold: .work does not hold a merged worktree" "remove landed removed" "$(row "$RUN_HOLD" /wt-dotwork)"
assert_dir_absent "hold: the merged worktree with .work is gone" "$ROOT_HOLD/wt-dotwork"
assert_eq "recovery: the archive keeps .work files" "dotwork plan" "$(recovered wt-dotwork)"
assert_eq "recovery: an oversized .work archive keeps the worktree rather than dropping .work" \
  "keep archive-too-large kept" "$(row "$RUN_HOLD" /wt-bigdotwork)"
assert_dir_exists "recovery: the worktree with oversized .work stays on disk" "$ROOT_HOLD/wt-bigdotwork"
assert_eq "recovery: build output that would pass the size cap is left out while .work stays archived" \
  "remove landed removed|dotwork plan" "$(row "$RUN_HOLD" /wt-bigdist)|$(recovered wt-bigdist)"

[[ $FAILED -eq 0 ]] || exit 1
