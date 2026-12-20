#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"

IFS=$'\t' read -r REPO_HOLD _ORIGIN_HOLD <<<"$(mkrepo_with_origin)"
printf '.work/\ndrafts/\nnode_modules/\n__pycache__/\ndist/\nscratch/\n*.local\n.claude/settings.local.json\n' >"$REPO_HOLD/.gitignore"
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

HOLD_SCRIPTS="$TEST_TMPDIR/hold-scripts"
mkdir -p "$TEST_TMPDIR/lib"
cp -p "$SCRIPT_DIR/../lib/gh.sh" "$TEST_TMPDIR/lib/"
HOLD_COUNT="$TEST_TMPDIR/hold-count"
mkdir -p "$HOLD_SCRIPTS/lib"
cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$SCRIPT_DIR/lib/worktree-claim-stale.sh" "$SCRIPT_DIR/lib/landed-work-parallel.sh" "$HOLD_SCRIPTS/lib/"
cp -p "$SCRIPT_DIR/worktree-root-resolve.sh" "$SCRIPT_DIR/worktree-root-legacy.sh" "$SCRIPT_DIR/landed-work.sh" \
  "$SCRIPT_DIR/worktree-include.sh" "$SCRIPT_DIR/worktree-claim.sh" "$SCRIPT_DIR/reap-stale-plugin-records.sh" "$HOLD_SCRIPTS/"
cat >"$HOLD_SCRIPTS/worktree-held-files.sh" <<EOF
#!/usr/bin/env bash
case "\$1" in
  */wt-unread) printf 'no birth time\n' >&2; exit 3 ;;
  */wt-recheck)
    printf x >>"$HOLD_COUNT"
    [[ "\$(wc -c <"$HOLD_COUNT")" -le 1 ]] && exit 0
    printf 'drafts/late.md\n'; exit 1 ;;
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

IFS=$'\t' read -r REPO_NM _ORIGIN_NM <<<"$(mkrepo_with_origin)"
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

ROOT_AGE="$TEST_TMPDIR/root-age"
mkdir -p "$ROOT_AGE"
for n in aged recent big bigdotwork dist bigdist faildist; do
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
for b in feat/coll feat-coll; do
  wt="$ROOT_AGE/wt-${b//\//_}"
  git -C "$REPO_HOLD" worktree add -q -b "$b" "$wt" origin/main >/dev/null 2>&1
  commit_at "$wt" "${b//\//_}.txt" "$b" "$b" "$OLD_TS"
  {
    git -C "$wt" push -q -u origin "$b"
    git -C "$wt" push -q origin "HEAD:refs/heads/keep-$b"
    git -C "$REPO_HOLD" push -q origin --delete "$b"
  } >/dev/null 2>&1
  touch -d "@$OLD_TS" "$wt/.git"
  mkdir -p "$wt/drafts"
  printf '%s\n' "$b" >"$wt/drafts/out.txt"
done
mkdir -p "$ROOT_AGE/wt-aged/drafts" "$ROOT_AGE/wt-recent/drafts" "$ROOT_AGE/wt-big/drafts" "$ROOT_AGE/wt-bigdotwork/.work" "$ROOT_AGE/wt-dist/dist" "$ROOT_AGE/wt-dist/node_modules/x" \
  "$ROOT_AGE/wt-dist/scratch" "$ROOT_AGE/wt-dist/.work"
printf 'aged plan\n' >"$ROOT_AGE/wt-aged/drafts/PLAN.md"
printf 'recent plan\n' >"$ROOT_AGE/wt-recent/drafts/PLAN.md"
head -c 3000000 /dev/urandom >"$ROOT_AGE/wt-big/drafts/blob.bin"
head -c 3000000 /dev/urandom >"$ROOT_AGE/wt-bigdotwork/.work/blob.bin"
printf 'bundle\n' >"$ROOT_AGE/wt-dist/dist/app.js"
printf 'dep\n' >"$ROOT_AGE/wt-dist/node_modules/x/index.js"
printf 'scratch note\n' >"$ROOT_AGE/wt-dist/scratch/note.md"
printf 'work note\n' >"$ROOT_AGE/wt-dist/.work/note.md"
mkdir -p "$ROOT_AGE/wt-bigdist/dist" "$ROOT_AGE/wt-bigdist/.work"
head -c 3000000 /dev/urandom >"$ROOT_AGE/wt-bigdist/dist/app.bin"
printf 'keep work note\n' >"$ROOT_AGE/wt-bigdist/.work/note.md"
mkdir -p "$ROOT_AGE/wt-faildist/dist"
printf 'locked\n' >"$ROOT_AGE/wt-faildist/dist/locked.js"
chmod 000 "$ROOT_AGE/wt-faildist/dist/locked.js"
AGED_HEAD="$(git -C "$ROOT_AGE/wt-aged" rev-parse HEAD)"
# shellcheck source=lib/worktree-recovery.sh
source "$SCRIPT_DIR/lib/worktree-recovery.sh"
recovery_write "$REPO_HOLD" "$ROOT_AGE/wt-aged" old "$AGED_HEAD" "$REPO_HOLD/.work/reaped" 1577836800 2 1 || exit 1
OLD_ARCHIVE="$RECOVERY_ARCHIVE"
touch -d '@1577836800' "$OLD_ARCHIVE"
AGE_NOW=$(($(date +%s) + 31 * 86400))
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
RUN_AGE="$(reap_age)"
assert_eq "age: the aged worktree is removed" "remove aged removed" "$(row "$RUN_AGE" /wt-aged)"
assert_dir_absent "age: the aged worktree is gone" "$ROOT_AGE/wt-aged"
assert_eq "recovery: an archive over the size cap keeps the worktree" "keep archive-too-large kept" "$(row "$RUN_AGE" /wt-big)"
assert_dir_exists "recovery: the worktree kept for its archive stays on disk" "$ROOT_AGE/wt-big"
assert_eq "recovery: an oversized .work archive keeps the worktree rather than dropping .work" "keep archive-too-large kept" "$(row "$RUN_AGE" /wt-bigdotwork)"
assert_dir_exists "recovery: the worktree with oversized .work stays on disk" "$ROOT_AGE/wt-bigdotwork"
assert_eq "recovery: a landed worktree is removed after its archive" "remove landed removed" "$(row "$RUN_AGE" /wt-dist)"
AGED_REF="$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-aged"))) | .facts["worktree-reap"].recovery_ref' "$RUN_AGE")"
AGED_ARCHIVE="$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-aged"))) | .facts["worktree-reap"].recovery_archive' "$RUN_AGE")"
assert_eq "recovery: the ref keeps the removed worktree's commit" "$AGED_HEAD" "$(git -C "$REPO_HOLD" rev-parse -q --verify "$AGED_REF")"
RESTORE="$TEST_TMPDIR/restore-aged"
mkdir -p "$RESTORE"
tar -xzf "$AGED_ARCHIVE" -C "$RESTORE"
assert_eq "recovery: the archive restores the held file byte for byte" "aged plan" "$(cat "$RESTORE/drafts/PLAN.md")"
assert_contains "recovery: the manifest names the worktree's HEAD" "$(cat "$RESTORE/MANIFEST.txt")" "head	$AGED_HEAD"
DIST_ARCHIVE="$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-dist"))) | .facts["worktree-reap"].recovery_archive' "$RUN_AGE")"
assert_eq "recovery: the archive keeps build output and leaves dependency caches out" "dist/app.js" \
  "$(tar -tzf "$DIST_ARCHIVE" | grep -v -e MANIFEST.txt -e '/$' -e '^scratch/' -e '^\.work/' | paste -sd ' ')"
assert_eq "recovery: the archive keeps a folder the repository names in worktree_regenerable_folders" "scratch note" \
  "$(tar -xzOf "$DIST_ARCHIVE" scratch/note.md 2>/dev/null)"
assert_eq "recovery: the archive keeps .work files" "work note" \
  "$(tar -xzOf "$DIST_ARCHIVE" .work/note.md 2>/dev/null)"
BIGDIST_ARCHIVE="$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-bigdist"))) | .facts["worktree-reap"].recovery_archive' "$RUN_AGE")"
assert_eq "recovery: build output that would pass the size cap is left out while .work stays archived" \
  "remove landed removed|.work/note.md|keep work note" \
  "$(row "$RUN_AGE" /wt-bigdist)|$(tar -tzf "$BIGDIST_ARCHIVE" | grep -v -e MANIFEST.txt -e '/$' | paste -sd ' ')|$(tar -xzOf "$BIGDIST_ARCHIVE" .work/note.md 2>/dev/null)"
if [[ ! -r "$ROOT_AGE/wt-faildist/dist/locked.js" ]] 2>/dev/null; then
  assert_eq "recovery: an archive whose build output cannot be written is written again without it" \
    "remove landed removed" "$(row "$RUN_AGE" /wt-faildist)"
else
  pass "recovery: skipped the unreadable build-output case; this platform cannot make a file unreadable"
fi
assert_eq "recovery: a ref past 90 days is deleted" "" "$(git -C "$REPO_HOLD" for-each-ref --format=x refs/reaped/20200101T000000Z/)"
assert_dir_absent "recovery: an archive past 30 days is deleted" "$OLD_ARCHIVE"
COLL_A="$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-feat_coll"))) | .facts["worktree-reap"].recovery_archive' "$RUN_AGE")"
COLL_B="$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-feat-coll"))) | .facts["worktree-reap"].recovery_archive' "$RUN_AGE")"
assert_eq "recovery: branches that slug alike get separate archives" "feat/coll|feat-coll" \
  "$(tar -xzOf "$COLL_A" drafts/out.txt)|$(tar -xzOf "$COLL_B" drafts/out.txt)"
assert_eq "recovery: the run line counts refs, archives and expiries" "7 7 true" \
  "$(tail -n 1 "$RUN_AGE" | jq -r '.recovery | "\(.refs) \(.archives) \(.expired_refs >= 1 and .expired_archives >= 1)"')"

IFS=$'\t' read -r REPO_REL _ORIGIN_REL <<<"$(mkrepo_with_origin)"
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
JUDGE_REL="$TEST_TMPDIR/judge-release"
cat >"$JUDGE_REL" <<EOF2
#!/usr/bin/env bash
cat >/dev/null
jq -c . "$SCRIPT_DIR/fixtures/worktree-review-lane/judge-result-release.json"
EOF2
chmod +x "$JUDGE_REL"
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

lane_judge() {
  CLAUDE_CONFIG_DIR="$CFG" WORKTREE_REVIEW_JUDGE="$JUDGE_REL" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$SCRIPT_DIR/worktree-review-lane.sh" --cap 5 >/dev/null 2>&1
}
ROOT_REV="$TEST_TMPDIR/root-rev"
mkdir -p "$ROOT_REV"
for n in gone revoked; do
  git -C "$REPO_REL" worktree add -q --no-track -b "feat/rev-$n" "$ROOT_REV/wt-$n" origin/main >/dev/null 2>&1
  commit_at "$ROOT_REV/wt-$n" "$n.txt" "$n" "$n" "$OLD_TS"
  touch -d "@$OLD_TS" "$ROOT_REV/wt-$n/.git"
done
REV_SCRIPTS="$TEST_TMPDIR/rev-scripts"
REV_COUNT="$TEST_TMPDIR/rev-count"
mkdir -p "$REV_SCRIPTS" "$REV_COUNT"
cp -pR "$HOLD_SCRIPTS"/. "$REV_SCRIPTS/"
cat >"$REV_SCRIPTS/worktree-held-files.sh" <<EOF
#!/usr/bin/env bash
case "\$1" in
  */wt-gone | */wt-revoked)
    printf x >>"$REV_COUNT/\${1##*/}"
    if [[ "\$(wc -c <"$REV_COUNT/\${1##*/}")" -eq 2 ]]; then
      f="$XDG_STATE_HOME/worktree-reap/verdicts/\$(printf '%s' "\$1" | sha256sum | cut -d ' ' -f 1).json"
      case "\$1" in
        */wt-gone) rm -f -- "\$f" ;;
        *) sed 's/"verdict":"release"/"verdict":"keep"/' "\$f" >"\$f.tmp" && mv -- "\$f.tmp" "\$f" ;;
      esac
    fi
    ;;
  */wt-late)
    printf x >>"$REV_COUNT/wt-late"
    [[ "\$(wc -c <"$REV_COUNT/wt-late")" -eq 2 ]] && printf 'late edit\n' >"\$1/app.env"
    ;;
esac
exec bash "$SCRIPT_DIR/worktree-held-files.sh" "\$@"
EOF
run_reap --root "$ROOT_REV" --dry-run --no-cache >/dev/null
lane_judge
RUN_REV="$(WORKTREE_REAP_SCRIPTS="$REV_SCRIPTS" run_reap --root "$ROOT_REV" --no-cache)"
assert_eq "release: a verdict file deleted between the analysis and the removal keeps the row in review" \
  "review stranded kept" "$(row "$RUN_REV" /wt-gone)"
assert_eq "release: a verdict rewritten as keep between the analysis and the removal keeps the row in review" \
  "review stranded kept" "$(row "$RUN_REV" /wt-revoked)"
assert_dir_exists "release: the worktree whose verdict file was deleted mid-run stays on disk" "$ROOT_REV/wt-gone"
assert_dir_exists "release: the worktree whose verdict became keep mid-run stays on disk" "$ROOT_REV/wt-revoked"
assert_eq "release: the revoke stub ran at the removal-time recheck" "0 keep" \
  "$(cat "$XDG_STATE_HOME"/worktree-reap/verdicts/*.json | jq -rs '"\([.[] | select(.path | endswith("/wt-gone"))] | length) \(.[] | select(.path | endswith("/wt-revoked")) | .verdict)"')"

IFS=$'\t' read -r REPO_CAR _ORIGIN_CAR <<<"$(mkrepo_with_origin)"
printf '*.env\n.work/\n' >"$REPO_CAR/.gitignore"
printf '*.env' >"$REPO_CAR/.worktreeinclude"
git -C "$REPO_CAR" add .gitignore .worktreeinclude
GIT_AUTHOR_DATE="@$OLD_TS +0000" GIT_COMMITTER_DATE="@$OLD_TS +0000" git -C "$REPO_CAR" commit -qm include
git -C "$REPO_CAR" push -q origin main >/dev/null 2>&1
printf 'main-env\n' >"$REPO_CAR/app.env"
ROOT_CAR="$TEST_TMPDIR/root-car"
mkdir -p "$ROOT_CAR"
for n in kept edited late; do
  git -C "$REPO_CAR" worktree add -q --no-track -b "feat/car-$n" "$ROOT_CAR/wt-$n" origin/main >/dev/null 2>&1
  bash "$SCRIPT_DIR/worktree-include.sh" copy --from "$REPO_CAR" --to "$ROOT_CAR/wt-$n" >/dev/null 2>&1
  commit_at "$ROOT_CAR/wt-$n" "$n.txt" "$n" "$n" "$OLD_TS"
  touch -d "@$OLD_TS" "$ROOT_CAR/wt-$n/.git"
  [[ "$n" == late ]] || printf 'worktree-env\n' >"$ROOT_CAR/wt-$n/app.env"
done
run_reap --root "$ROOT_CAR" --dry-run --no-cache >/dev/null
lane_judge
printf 'worktree-env, edited again\n' >"$ROOT_CAR/wt-edited/app.env"
RUN_CAR="$(WORKTREE_REAP_SCRIPTS="$REV_SCRIPTS" run_reap --root "$ROOT_CAR" --no-cache)"
assert_eq "release: a released row whose already-modified carried file is untouched is removed as released" \
  "remove released removed" "$(row "$RUN_CAR" /wt-kept)"
assert_eq "release: editing an already-modified carried file after the verdict keeps the row in review" \
  "review stranded kept stale" "$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-edited"))) | "\(.verdict) \(.reason) \(.outcome) \(.facts["worktree-reap"].release)"' "$RUN_CAR")"
assert_eq "release: the carried edit survives on disk" "worktree-env, edited again" "$(cat "$ROOT_CAR/wt-edited/app.env")"
assert_eq "release: a carried file first edited between the analysis and the removal keeps the row in review" \
  "review stranded kept" "$(row "$RUN_CAR" /wt-late)"
assert_eq "release: the late carried edit survives on disk" "late edit" "$(cat "$ROOT_CAR/wt-late/app.env" 2>/dev/null)"

[[ $FAILED -eq 0 ]] || exit 1
assert_contains "recovery: the report names the recovery refs and archives" "$(bash "$REAP" --report "$RUN_AGE" 2>&1)" "recovery: 7 ref(s)"
assert_eq "recovery: a run with nothing to remove still counts the stored recovery" "7 7" \
  "$(tail -n 1 "$(reap_age --dry-run)" | jq -r '.recovery | "\(.refs) \(.archives)"')"

[[ $FAILED -eq 0 ]] || exit 1
