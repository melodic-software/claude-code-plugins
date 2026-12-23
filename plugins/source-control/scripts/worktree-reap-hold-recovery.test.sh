#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
make_hold_repo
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

assert_contains "recovery: the report names the recovery refs and archives" "$(bash "$REAP" --report "$RUN_AGE" 2>&1)" "recovery: 7 ref(s)"
assert_eq "recovery: a run with nothing to remove still counts the stored recovery" "7 7" \
  "$(tail -n 1 "$(reap_age --dry-run)" | jq -r '.recovery | "\(.refs) \(.archives)"')"

[[ $FAILED -eq 0 ]] || exit 1
