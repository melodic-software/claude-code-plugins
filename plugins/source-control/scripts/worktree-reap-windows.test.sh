#!/usr/bin/env bash
# test-scope: plugins/source-control/lefthook/lib/automation-conventions-query.jq
# test-scope: plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/worktree-reap-engine.sh plugins/source-control/scripts/worktree-reap-plugin-records.sh plugins/source-control/scripts/lib/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
wrap_reap_scripts
printf '{"plugins": {}}\n' >"$CFG/plugins/installed_plugins.json"

WIN_CAPTURE=$'C:\\WINDOWS\\system32\\sihost.exe\r\nsihost.exe\r\n' # portability-ok: a literal Windows path, not a regex
shim="$(win_shim MINGW64_NT-10.0-26100 "$WIN_CAPTURE")"
landed_root root-win-lock >/dev/null || exit 2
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

[[ $FAILED -eq 0 ]] || exit 1
