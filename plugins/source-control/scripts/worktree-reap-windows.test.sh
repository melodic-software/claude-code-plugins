#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/lib/worktree-cleanup-ops.sh plugins/source-control/scripts/lib/worktree-recovery-unregistered.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
wrap_reap_scripts
printf '{"plugins": {}}\n' >"$CFG/plugins/installed_plugins.json"

ROOT_WIN="$TEST_TMPDIR/root-win"
landed_root root-win >/dev/null

for os in MINGW64_NT-10.0-26100 MSYS_NT-10.0-26100 CYGWIN_NT-10.0-26100; do
  shim="$(win_shim "$os" '')"
  BEFORE_WIN="$(latest_run)"
  WIN_ERR="$(reap_env env PATH="$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    bash "$REAP" --root "$ROOT_WIN" --log "$TEST_TMPDIR/win-$os.log" --no-pr-proof 2>&1 >/dev/null)"
  assert_exit "Windows bash ($os): a reap whose process query reads no process refuses with exit 3" 3 "$?"
  assert_contains "Windows bash ($os): the refusal names why on stderr" "$WIN_ERR" "cannot see native Windows processes"
  assert_eq "Windows bash ($os): the refusal writes no run file" "$BEFORE_WIN" "$(latest_run)"
  assert_file_absent "Windows bash ($os): the refusal opens no log" "$TEST_TMPDIR/win-$os.log"
done
assert_dir_exists "Windows bash: the refused reap leaves the landed worktree" "$ROOT_WIN/wt"
reap_env env PATH="$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$ROOT_WIN" --dry-run --no-log >/dev/null 2>&1
assert_exit "Windows bash: a dry run whose process query reads no process refuses with exit 3" 3 "$?"

WIN_CAPTURE=$'C:\\WINDOWS\\system32\\sihost.exe\r\nsihost.exe\r\n' # portability-ok: a literal Windows path, not a regex
shim="$(win_shim MINGW64_NT-10.0-26100 "$WIN_CAPTURE")"
RUN_WIN_DRY="$(
  reap_env env PATH="$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    bash "$REAP" --root "$ROOT_WIN" --dry-run --no-log --no-pr-proof >/dev/null 2>&1
  latest_run
)"
assert_eq "Windows bash: with readable processes that name no worktree, a dry run proposes the landed worktree" \
  "remove landed would-remove" "$(row "$RUN_WIN_DRY" /root-win/wt)"
assert_dir_exists "Windows bash: the dry run renames nothing" "$ROOT_WIN/wt"

landed_root root-native-late >/dev/null
late_shim="$(win_shim MINGW64_NT-10.0-26100 "$WIN_CAPTURE")"
native="$(physical_dir "$TEST_TMPDIR/root-native-late/wt")"
if $is_windows; then native="$(cygpath -m -l -- "$native")"; fi
cat >"$late_shim/git" <<'EOF'
#!/usr/bin/env bash
if [[ "$3" == ls-files && "$4" == -o && -n "$("$LATE_GIT" -C "$LATE_WT" for-each-ref --count=1 --format=x refs/reaped/)" ]]; then
  touch "$LATE_OPEN"
fi
exec "$LATE_GIT" "$@"
EOF
chmod +x "$late_shim/git"
cat >>"$late_shim/powershell.exe" <<'EOF'
if [[ -f "$LATE_OPEN" ]]; then
  printf '\neditor.exe "%s/file"\n' "$LATE_NATIVE"
fi
EOF
reap_env env PATH="$late_shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" LATE_WT="$TEST_TMPDIR/root-native-late/wt" LATE_NATIVE="$native" \
  LATE_GIT="$(command -v git)" LATE_OPEN="$late_shim/open" \
  bash "$REAP" --root "$TEST_TMPDIR/root-native-late" --no-log --no-pr-proof >/dev/null 2>&1
rm -- "$late_shim/git"
assert_file_exists "Windows bash: the editor opened during the final scan" "$late_shim/open"
assert_eq "Windows bash: a native process entering during the last file scan prevents removal" \
  "keep process-entered kept" "$(row "$(latest_run)" /root-native-late/wt)"
assert_dir_exists "Windows bash: the new process retains its worktree" "$TEST_TMPDIR/root-native-late/wt"
shim="$(win_shim MINGW64_NT-10.0-26100 "$WIN_CAPTURE")"

REPO_WIN_LOCK="$(landed_root root-win-lock)" || exit 2
WIN_LOCK_REASON="$(make_lock_reason "win-stale")"
git -C "$REPO_WIN_LOCK" worktree lock --reason "$WIN_LOCK_REASON" "$TEST_TMPDIR/root-win-lock/wt"
NO_MOVE_BIN="$TEST_TMPDIR/no-move-bin"
mkdir -p "$NO_MOVE_BIN"
cat >"$NO_MOVE_BIN/git" <<EOF
#!/usr/bin/env bash
case " \$* " in
*" worktree move "*)
  echo "fatal: failed to move: Permission denied" >&2
  exit 128
  ;;
*) exec "$REAL_GIT" "\$@" ;;
esac
EOF
chmod +x "$NO_MOVE_BIN/git"
INSTALLED="$CFG/plugins/installed_plugins.json"
cp -p "$INSTALLED" "$INSTALLED.bak"
jq --arg p "$(physical_dir "$TEST_TMPDIR/root-win-lock/wt")" \
  '.plugins["winlock@m"] = [{"scope": "project", "projectPath": $p, "installPath": "/tmp/p6"}]' \
  "$INSTALLED.bak" >"$INSTALLED"
OUT_WIN_LOCK_DRY="$(reap_env env PATH="$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$TEST_TMPDIR/root-win-lock" --dry-run --no-log --no-pr-proof 2>&1)"
assert_contains "Windows bash: the reap counts the plugin record of the worktree whose rename it will be refused" \
  "$OUT_WIN_LOCK_DRY" "leaves 1 project-scope plugin record(s)"
: >"$REAP_LOG"
OUT_WIN_REFUSED="$(
  reap_env env PATH="$NO_MOVE_BIN:$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_SCRIPTS="$WRAP_SCRIPTS" \
    bash "$REAP" --root "$TEST_TMPDIR/root-win-lock" --no-log --no-pr-proof 2>&1
)"
RUN_WIN_REFUSED="$(latest_run)"
mv -f "$INSTALLED.bak" "$INSTALLED"
assert_eq "Windows bash: a refused rename keeps the worktree" "remove rename-refused kept" \
  "$(row "$RUN_WIN_REFUSED" /root-win-lock/wt)"
assert_not_contains "Windows bash: a refused rename leaves the worktree's plugin records in place" \
  "$(cat "$REAP_LOG")" "root-win-lock"
assert_not_contains "Windows bash: a refused rename reports no reaped plugin record" "$OUT_WIN_REFUSED" "reaped its"
assert_dir_exists "Windows bash: the worktree whose rename was refused stays on disk" "$TEST_TMPDIR/root-win-lock/wt"
assert_contains "Windows bash: a refused rename restores the stale lock it lifted" \
  "$(git -C "$REPO_WIN_LOCK" worktree list --porcelain | awk -v RS= '/root-win-lock/')" "$WIN_LOCK_REASON"

REPO_WIN_STUCK="$(landed_root root-win-stuck)" || exit 2
WIN_STUCK_REASON="$(make_lock_reason "win-stuck-stale")"
git -C "$REPO_WIN_STUCK" worktree lock --reason "$WIN_STUCK_REASON" "$TEST_TMPDIR/root-win-stuck/wt"
STUCK_BIN="$TEST_TMPDIR/stuck-bin"
mkdir -p "$STUCK_BIN"
cat >"$STUCK_BIN/git" <<EOF
#!/usr/bin/env bash
case " \$* " in
*" worktree remove "* | *" worktree move "*.reap-*" "?*)
  echo "fatal: simulated failure" >&2
  exit 128
  ;;
*) exec "$REAL_GIT" "\$@" ;;
esac
EOF
chmod +x "$STUCK_BIN/git"
OUT_WIN_STUCK="$(reap_env env PATH="$STUCK_BIN:$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$TEST_TMPDIR/root-win-stuck" --no-log --no-pr-proof 2>&1)"
STUCK_AT="$(git -C "$REPO_WIN_STUCK" worktree list --porcelain | awk -v RS= '/root-win-stuck/')"
assert_contains "Windows bash: a failed removal whose rename back fails names where the worktree was left" \
  "$OUT_WIN_STUCK" "left at $(physical_dir "$TEST_TMPDIR/root-win-stuck")/wt.reap-"
assert_contains "Windows bash: that renamed worktree gets back the stale lock the reap lifted" "$STUCK_AT" "$WIN_STUCK_REASON"

reap_env env PATH="$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$ROOT_WIN" --no-log --no-pr-proof >/dev/null 2>&1
assert_exit "Windows bash: a reap with readable processes exits 0" 0 "$?"
assert_eq "Windows bash: the reap removes the landed worktree through its rename" "remove landed removed" \
  "$(row "$(latest_run)" /root-win/wt)"
assert_eq "Windows bash: the reap leaves neither the worktree nor its renamed copy" "" \
  "$(find "$ROOT_WIN" -mindepth 1 -maxdepth 1 -print)"

[[ $FAILED -eq 0 ]] || exit 1
