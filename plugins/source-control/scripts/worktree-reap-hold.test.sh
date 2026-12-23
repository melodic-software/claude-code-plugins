#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
make_hold_repo
printf 'same\n' >"$REPO_HOLD/settings.local"
OLD_NOTE="$TEST_TMPDIR/old-note.md"
printf 'old note\n' >"$OLD_NOTE"
touch -d "@$OLD_TS" "$OLD_NOTE"
ROOT_HOLD="$TEST_TMPDIR/root-hold"
mkdir -p "$ROOT_HOLD"
hold_wt() {
  local n="$1" wt="$ROOT_HOLD/wt-$1"
  git -C "$REPO_HOLD" worktree add -q -b "feat/hold-$n" "$wt" origin/main >/dev/null 2>&1
  commit_at "$wt" "$n.txt" "$n" "$n" "$OLD_TS"
  {
    git -C "$wt" push -q -u origin "feat/hold-$n"
    git -C "$wt" push -q origin "HEAD:refs/heads/keep-hold-$n"
    git -C "$REPO_HOLD" push -q origin --delete "feat/hold-$n"
  } >/dev/null 2>&1
  touch -d "@$OLD_TS" "$wt/.git"
}
for n in plan cp regen same unread recheck scratch dotwork; do hold_wt "$n"; done
mkdir -p "$ROOT_HOLD/wt-plan/drafts" "$ROOT_HOLD/wt-cp/drafts" "$ROOT_HOLD/wt-regen/node_modules/x" \
  "$ROOT_HOLD/wt-regen/pkg/__pycache__" "$ROOT_HOLD/wt-regen/dist" "$ROOT_HOLD/wt-regen/.claude" \
  "$ROOT_HOLD/wt-recheck/drafts" "$ROOT_HOLD/wt-dotwork/.work"
printf 'plan\n' >"$ROOT_HOLD/wt-plan/drafts/PLAN.md"
cp -p "$OLD_NOTE" "$ROOT_HOLD/wt-cp/drafts/note.md"
printf 'dep\n' >"$ROOT_HOLD/wt-regen/node_modules/x/index.js"
printf 'pyc\n' >"$ROOT_HOLD/wt-regen/pkg/__pycache__/m.pyc"
printf 'bundle\n' >"$ROOT_HOLD/wt-regen/dist/app.js"
printf '{"permissions":{"allow":["Bash(ls)"]}}\n' >"$ROOT_HOLD/wt-regen/.claude/settings.local.json"
printf 'same\n' >"$ROOT_HOLD/wt-same/settings.local"
mkdir -p "$ROOT_HOLD/wt-scratch/scratch"
printf 'tmp\n' >"$ROOT_HOLD/wt-scratch/scratch/out.txt"
printf 'dotwork plan\n' >"$ROOT_HOLD/wt-dotwork/.work/PLAN.md"

HELD="$SCRIPT_DIR/worktree-held-files.sh"
assert_eq "held files: a plan written after creation is listed" "drafts/PLAN.md" "$(bash "$HELD" "$ROOT_HOLD/wt-plan")"
held_rc=0
bash "$HELD" "$ROOT_HOLD/wt-regen" >/dev/null 2>&1 || held_rc=$?
assert_eq "held files: regenerable folders hold nothing" "0" "$held_rc"
held_rc=0
bash "$HELD" "$ROOT_HOLD/wt-dotwork" >/dev/null 2>&1 || held_rc=$?
assert_eq "held files: .work counts as regenerable and holds nothing" "0" "$held_rc"
assert_contains "held files: --print-regenerable includes .work" "$(bash "$HELD" --print-regenerable)" $'\n.work'
assert_not_contains "held files: --print-archive-excluded keeps .work out of archive exclusions" "$(bash "$HELD" --print-archive-excluded)" ".work"
held_rc=0
bash "$HELD" "$REPO_HOLD" >/dev/null 2>&1 || held_rc=$?
assert_eq "held files: a main checkout is a usage error" "2" "$held_rc"
PLAN_CT="$(stat -c %Z "$ROOT_HOLD/wt-plan/drafts/PLAN.md")" # portability-ok: ctime needs GNU stat, as worktree-held-files.sh does
assert_eq "held files: --newest-ctime ends the list with the newest held ctime" \
  "drafts/PLAN.md|# newest-ctime $PLAN_CT" "$(bash "$HELD" "$ROOT_HOLD/wt-plan" --newest-ctime | paste -sd '|')"
assert_eq "held files: --newest-ctime prints nothing when nothing is held" \
  "" "$(bash "$HELD" "$ROOT_HOLD/wt-regen" --newest-ctime)"
held_rc=0
bash "$HELD" "$ROOT_HOLD/wt-plan" --regenerable '*' >/dev/null 2>&1 || held_rc=$?
assert_eq "held files: a glob as a regenerable name is a usage error" "2" "$held_rc"

printf 'shared\n' >"$REPO_HOLD/shared.local"
ln "$REPO_HOLD/shared.local" "$ROOT_HOLD/wt-same/shared.local" || exit 1
cat >"$TEST_TMPDIR/cmp" <<'EOF'
#!/usr/bin/env bash
printf 'compared %s\n' "${4##*/}"
exec "$REAL_CMP" "$@"
EOF
chmod +x "$TEST_TMPDIR/cmp"
real_cmp="$(command -v cmp)"
comparisons="$(REAL_CMP="$real_cmp" PATH="$TEST_TMPDIR:$PATH" bash "$HELD" "$ROOT_HOLD/wt-same")" || exit 1
assert_eq "held files: compare separate copies but skip two names for the same file" "compared settings.local" "$comparisons"

make_hold_scripts

: >"$HOLD_COUNT"
RUN_HOLD="$(WORKTREE_REAP_SCRIPTS="$HOLD_SCRIPTS" run_reap --root "$ROOT_HOLD" --dry-run --no-cache)"
assert_eq "hold: a plan written after creation sends the worktree to review" \
  "review held-files kept" "$(row "$RUN_HOLD" /wt-plan)"
assert_eq "hold: a file copied in with cp -p (old mtime) still holds the worktree" \
  "review held-files kept" "$(row "$RUN_HOLD" /wt-cp)"
assert_eq "hold: regenerable and build-output folders and settings.local.json do not hold the worktree" \
  "remove landed would-remove" "$(row "$RUN_HOLD" /wt-regen)"
assert_eq "hold: a file identical to the main checkout's does not hold the worktree" \
  "remove landed would-remove" "$(row "$RUN_HOLD" /wt-same)"
assert_eq "hold: an unreadable creation time sends the worktree to review" \
  "review held-files-unreadable kept" "$(row "$RUN_HOLD" /wt-unread)"
assert_eq "hold: a repository's worktree_regenerable_folders entry does not hold the worktree" \
  "remove landed would-remove" "$(row "$RUN_HOLD" /wt-scratch)"
assert_eq "hold: .work in a merged worktree counts as regenerable and does not hold the worktree" \
  "remove landed would-remove" "$(row "$RUN_HOLD" /wt-dotwork)"
assert_eq "hold: a held row records the newest held file's age in days" "$(((NOW_TS - PLAN_CT) / 86400))" \
  "$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-plan"))) | .facts["worktree-held-files"].held_age_days' "$RUN_HOLD")"

: >"$HOLD_COUNT"
RUN_HOLD2="$(WORKTREE_REAP_SCRIPTS="$HOLD_SCRIPTS" run_reap --root "$ROOT_HOLD" --no-cache)"
assert_eq "hold: a file written between the check and the removal keeps the worktree" \
  "review held-files kept" "$(row "$RUN_HOLD2" /wt-recheck)"
assert_dir_exists "hold: the rechecked worktree stays on disk" "$ROOT_HOLD/wt-recheck"
assert_dir_exists "hold: a held worktree stays on disk" "$ROOT_HOLD/wt-plan"
assert_eq "hold: merged worktree with .work is removed" "remove landed removed" "$(row "$RUN_HOLD2" /wt-dotwork)"
assert_dir_absent "hold: merged worktree with .work is gone" "$ROOT_HOLD/wt-dotwork"
DOTWORK_ARCHIVE="$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-dotwork"))) | .facts["worktree-reap"].recovery_archive' "$RUN_HOLD2")"
assert_eq "hold: .work files in a removed merged worktree are archived into the recovery tarball" "dotwork plan" \
  "$(tar -xzOf "$DOTWORK_ARCHIVE" .work/PLAN.md 2>/dev/null)"

IFS=$'\t' read -r REPO_NM _ORIGIN_NM < <(mkrepo_with_origin) || exit 2
printf '*.env\ndrafts/\n' >"$REPO_NM/.gitignore"
printf '*.env' >"$REPO_NM/.worktreeinclude"
git -C "$REPO_NM" add .gitignore .worktreeinclude
GIT_AUTHOR_DATE="@$OLD_TS +0000" GIT_COMMITTER_DATE="@$OLD_TS +0000" git -C "$REPO_NM" commit -qm include
git -C "$REPO_NM" push -q origin main >/dev/null 2>&1
printf 'main-env\n' >"$REPO_NM/app.env"
ROOT_NM="$TEST_TMPDIR/root-nm"
WT_NM="$ROOT_NM/wt-nm"
git -C "$REPO_NM" worktree add -q -b feat/nm "$WT_NM" origin/main >/dev/null 2>&1
commit_at "$WT_NM" nm.txt nm nm "$OLD_TS"
{
  git -C "$WT_NM" push -q -u origin feat/nm
  git -C "$WT_NM" push -q origin HEAD:refs/heads/keep-nm
  git -C "$REPO_NM" push -q origin --delete feat/nm
} >/dev/null 2>&1
touch -d "@$OLD_TS" "$WT_NM/.git"
printf 'edited-env\n' >"$WT_NM/app.env"
mkdir -p "$WT_NM/drafts"
printf 'note\n' >"$WT_NM/drafts/note.md"
nm_run() {
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --root "$ROOT_NM" --dry-run --no-log --no-pr-proof 2>&1
}
nm_run >/dev/null
NM_OUT="$(nm_run)"
RUN_NM="$(latest_run)"
assert_eq "cache: a no-manifest verdict is reused" "review no-manifest hit" \
  "$(jq -rs '.[] | select(.type == "worktree") | "\(.verdict) \(.reason) \(.facts["worktree-reap"].cache // "full")"' "$RUN_NM")"
assert_eq "cache: a reused no-manifest row still records its held-file age" "number" \
  "$(jq -rs '.[] | select(.type == "worktree") | .facts["worktree-held-files"].held_age_days | tonumber | type' "$RUN_NM")"
assert_contains "cache: a reused no-manifest row keeps its carried-file detail" "$NM_OUT" "wt-nm (carried file differs from the main checkout)"

[[ $FAILED -eq 0 ]] || exit 1
