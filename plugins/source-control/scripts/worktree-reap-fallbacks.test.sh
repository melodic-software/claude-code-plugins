#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/lib/worktree-cleanup-ops.sh plugins/source-control/scripts/lib/worktree-recovery-unregistered.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
make_no_gnu_path

landed_root root-nognu >/dev/null
ROOT_NOGNU="$TEST_TMPDIR/root-nognu"
NOGNU_LOG="$TEST_TMPDIR/nognu.log"
OUT_NOGNU="$(reap_env env PATH="$NO_GNU_PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$ROOT_NOGNU" --log "$NOGNU_LOG" --no-pr-proof 2>&1)"
assert_exit "no GNU tools: a reap through every fallback exits 0" 0 "$?"
NOGNU_FALLBACKS="find -printf: readlink,timeout: shell watchdog,flock: perl"
$is_windows || NOGNU_FALLBACKS="realpath -e: cd -P,$NOGNU_FALLBACKS"
assert_contains "no GNU tools: the run names each fallback it took" "$OUT_NOGNU" "tool fallbacks: $NOGNU_FALLBACKS"
assert_contains "no GNU tools: the cd -P fallback resolves the root" "$OUT_NOGNU" "roots $(physical_dir "$ROOT_NOGNU")"
assert_dir_absent "no GNU tools: the readlink scan sees /proc entries, so the landed worktree is removed" "$ROOT_NOGNU/wt"

PROC_NOGNU="$TEST_TMPDIR/proc-nognu"
landed_root root-nognu-held >/dev/null
ROOT_NOGNU_HELD="$TEST_TMPDIR/root-nognu-held"
mkdir -p "$PROC_NOGNU/4343"
ln -s "$(physical_dir "$ROOT_NOGNU_HELD/wt")" "$PROC_NOGNU/4343/cwd"
reap_env env PATH="$NO_GNU_PATH" WORKTREE_REAP_PROC_ROOT="$PROC_NOGNU" \
  bash "$REAP" --root "$ROOT_NOGNU_HELD" --no-log --no-pr-proof >/dev/null 2>&1
assert_eq "no GNU tools: the readlink scan finds a process holding the worktree" "keep process-holds kept" "$(row "$(latest_run)" /root-nognu-held/wt)"
assert_dir_exists "no GNU tools: the held worktree stays on disk" "$ROOT_NOGNU_HELD/wt"

OUT_NOGNU_LOCK="$(
  (
    exec 8>"$NOGNU_LOG.lock"
    lock_fd8
    reap_env env PATH="$NO_GNU_PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
      bash "$REAP" --root "$ROOT_NOGNU_HELD" --log "$NOGNU_LOG" --no-pr-proof 2>&1
  )
)"
assert_exit "no flock: perl's lock sees a held log lock and exits 0" 0 "$?"
assert_contains "no flock: perl's lock reports the other run" "$OUT_NOGNU_LOCK" "another reap run holds"

FARM_NOPERL="$TEST_TMPDIR/path-no-flock-perl"
path_without "$FARM_NOPERL" flock perl powershell
NOPERL_ERR="$(reap_env env PATH="$FARM_NOPERL$PS_PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$ROOT_NOGNU_HELD" --log "$TEST_TMPDIR/noperl.log" --no-pr-proof 2>&1 >/dev/null)"
assert_exit "no flock or perl: --log refuses with exit 2" 2 "$?"
assert_contains "no flock or perl: the refusal names --no-log" "$NOPERL_ERR" "pass --no-log"
reap_env env PATH="$FARM_NOPERL$PS_PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$ROOT_NOGNU_HELD" --no-log --dry-run --no-pr-proof >/dev/null 2>&1
assert_exit "no flock or perl: --no-log still runs" 0 "$?"

[[ $FAILED -eq 0 ]] || exit 1
