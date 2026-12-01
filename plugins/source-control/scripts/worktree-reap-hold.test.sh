#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"

IFS=$'\t' read -r REPO_HOLD _ORIGIN_HOLD <<<"$(mkrepo_with_origin)"
printf '.work/\nnode_modules/\n__pycache__/\ndist/\nscratch/\n*.local\n.claude/settings.local.json\n' >"$REPO_HOLD/.gitignore"
mkdir -p "$REPO_HOLD/docs/conventions"
printf 'worktree_regenerable_folders:\n  - scratch\n  - "*"\n' >"$REPO_HOLD/docs/conventions/source-control.yaml"
git -C "$REPO_HOLD" add .gitignore docs/conventions/source-control.yaml
GIT_AUTHOR_DATE="@$OLD_TS +0000" GIT_COMMITTER_DATE="@$OLD_TS +0000" git -C "$REPO_HOLD" commit -qm ignore
git -C "$REPO_HOLD" push -q origin main >/dev/null 2>&1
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
for n in plan cp regen same unread recheck scratch; do hold_wt "$n"; done
mkdir -p "$ROOT_HOLD/wt-plan/.work" "$ROOT_HOLD/wt-cp/.work" "$ROOT_HOLD/wt-regen/node_modules/x" \
  "$ROOT_HOLD/wt-regen/pkg/__pycache__" "$ROOT_HOLD/wt-regen/dist" "$ROOT_HOLD/wt-regen/.claude" "$ROOT_HOLD/wt-recheck/.work"
printf 'plan\n' >"$ROOT_HOLD/wt-plan/.work/PLAN.md"
cp -p "$OLD_NOTE" "$ROOT_HOLD/wt-cp/.work/note.md"
printf 'dep\n' >"$ROOT_HOLD/wt-regen/node_modules/x/index.js"
printf 'pyc\n' >"$ROOT_HOLD/wt-regen/pkg/__pycache__/m.pyc"
printf 'bundle\n' >"$ROOT_HOLD/wt-regen/dist/app.js"
printf '{"permissions":{"allow":["Bash(ls)"]}}\n' >"$ROOT_HOLD/wt-regen/.claude/settings.local.json"
printf 'same\n' >"$ROOT_HOLD/wt-same/settings.local"
mkdir -p "$ROOT_HOLD/wt-scratch/scratch"
printf 'tmp\n' >"$ROOT_HOLD/wt-scratch/scratch/out.txt"

HELD="$SCRIPT_DIR/worktree-held-files.sh"
assert_eq "held files: a plan written after creation is listed" ".work/PLAN.md" "$(bash "$HELD" "$ROOT_HOLD/wt-plan")"
held_rc=0
bash "$HELD" "$ROOT_HOLD/wt-regen" >/dev/null 2>&1 || held_rc=$?
assert_eq "held files: regenerable folders hold nothing" "0" "$held_rc"
held_rc=0
bash "$HELD" "$REPO_HOLD" >/dev/null 2>&1 || held_rc=$?
assert_eq "held files: a main checkout is a usage error" "2" "$held_rc"
PLAN_CT="$(stat -c %Z "$ROOT_HOLD/wt-plan/.work/PLAN.md")" # portability-ok: ctime needs GNU stat, as worktree-held-files.sh does
assert_eq "held files: --newest-ctime ends the list with the newest held ctime" \
  ".work/PLAN.md|# newest-ctime $PLAN_CT" "$(bash "$HELD" "$ROOT_HOLD/wt-plan" --newest-ctime | paste -sd '|')"
assert_eq "held files: --newest-ctime prints nothing when nothing is held" \
  "" "$(bash "$HELD" "$ROOT_HOLD/wt-regen" --newest-ctime)"
held_rc=0
bash "$HELD" "$ROOT_HOLD/wt-plan" --regenerable '*' >/dev/null 2>&1 || held_rc=$?
assert_eq "held files: a glob as a regenerable name is a usage error" "2" "$held_rc"

HOLD_SCRIPTS="$TEST_TMPDIR/hold-scripts"
mkdir -p "$TEST_TMPDIR/lib"
cp -p "$SCRIPT_DIR/../lib/gh.sh" "$TEST_TMPDIR/lib/"
HOLD_COUNT="$TEST_TMPDIR/hold-count"
mkdir -p "$HOLD_SCRIPTS/lib"
cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$HOLD_SCRIPTS/lib/"
cp -p "$SCRIPT_DIR/worktree-root-resolve.sh" "$SCRIPT_DIR/worktree-root-legacy.sh" "$SCRIPT_DIR/landed-work.sh" \
  "$SCRIPT_DIR/worktree-include.sh" "$SCRIPT_DIR/worktree-claim.sh" "$SCRIPT_DIR/reap-stale-plugin-records.sh" "$HOLD_SCRIPTS/"
cat >"$HOLD_SCRIPTS/worktree-held-files.sh" <<EOF
#!/usr/bin/env bash
case "\$1" in
  */wt-unread) printf 'no birth time\n' >&2; exit 3 ;;
  */wt-recheck)
    printf x >>"$HOLD_COUNT"
    [[ "\$(wc -c <"$HOLD_COUNT")" -le 1 ]] && exit 0
    printf '.work/late.md\n'; exit 1 ;;
esac
exec bash "$SCRIPT_DIR/worktree-held-files.sh" "\$@"
EOF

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
assert_eq "hold: a held row records the newest held file's age in days" "$(((NOW_TS - PLAN_CT) / 86400))" \
  "$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-plan"))) | .facts["worktree-held-files"].held_age_days' "$RUN_HOLD")"

: >"$HOLD_COUNT"
RUN_HOLD2="$(WORKTREE_REAP_SCRIPTS="$HOLD_SCRIPTS" run_reap --root "$ROOT_HOLD" --no-cache)"
assert_eq "hold: a file written between the check and the removal keeps the worktree" \
  "review held-files kept" "$(row "$RUN_HOLD2" /wt-recheck)"
assert_dir_exists "hold: the rechecked worktree stays on disk" "$ROOT_HOLD/wt-recheck"
assert_dir_exists "hold: a held worktree stays on disk" "$ROOT_HOLD/wt-plan"

IFS=$'\t' read -r REPO_NM _ORIGIN_NM <<<"$(mkrepo_with_origin)"
printf '*.env\n.work/\n' >"$REPO_NM/.gitignore"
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
mkdir -p "$WT_NM/.work"
printf 'note\n' >"$WT_NM/.work/note.md"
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
