#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
WIN_SHIM="$TEST_TMPDIR/win-shim"
WIN_ROOT="$TEST_TMPDIR/win-root"
mkdir -p "$WIN_SHIM" "$WIN_ROOT"
export WORKTREE_IN_USE_CODEX_DIR="$TEST_TMPDIR/codex-empty" WORKTREE_IN_USE_ANTIGRAVITY_DIR="$TEST_TMPDIR/agy-empty"
export CLAUDE_CONFIG_DIR="$CFG" WORKTREE_IN_USE_CLAUDE_DIR="$CFG"
mkdir -p "$WORKTREE_IN_USE_CODEX_DIR" "$WORKTREE_IN_USE_ANTIGRAVITY_DIR"
printf '#!/usr/bin/env bash\necho MINGW64_NT-10.0-26100\n' >"$WIN_SHIM/uname"
printf '#!/usr/bin/env bash\nexit 0\n' >"$WIN_SHIM/powershell.exe"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "${@: -1}"\n' >"$WIN_SHIM/cygpath"
chmod +x "$WIN_SHIM"/*
WIN_ERR="$(env PATH="$WIN_SHIM:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$SCRIPT_DIR/worktree-cleanup.sh" --root "$WIN_ROOT" --dry-run --no-log --no-pr-proof 2>&1 >/dev/null)"
assert_exit "Windows bash: a cleanup whose process query reads no process refuses with exit 3" 3 "$?"
assert_contains "Windows bash: the cleanup refusal names why on stderr" "$WIN_ERR" "cannot see native Windows processes"
# portability-ok: Windows path fixture; \W and \s are the WINDOWS and system32 segments, not GNU regex escapes
printf '#!/usr/bin/env bash\n[[ "$*" == *Win32_Process* ]] || exit 0\nprintf "%%s\\r\\n" "C:\\\\WINDOWS\\\\system32\\\\sihost.exe" sihost.exe\n' >"$WIN_SHIM/powershell.exe"
env PATH="$WIN_SHIM:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$SCRIPT_DIR/worktree-cleanup.sh" --root "$WIN_ROOT" --dry-run --no-log --no-pr-proof >/dev/null 2>&1
assert_exit "Windows bash: a cleanup whose process query reads processes runs" 0 "$?"

[[ $FAILED -eq 0 ]] || exit 1
