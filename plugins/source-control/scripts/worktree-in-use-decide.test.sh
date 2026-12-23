#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
# shellcheck source=lib/worktree-in-use.sh
source "$SCRIPT_DIR/lib/worktree-in-use.sh"

EMPTY_CODEX="$TEST_TMPDIR/codex-empty"
EMPTY_AGY="$TEST_TMPDIR/agy-empty"
mkdir -p "$EMPTY_CODEX" "$EMPTY_AGY"
NOW_BASE=$(date +%s)

MATCH_STUB="$TEST_TMPDIR/match-stub"
mkdir -p "$MATCH_STUB"
printf '{}\n' >"$MATCH_STUB/report.json"
printf 'raise RuntimeError("matcher crashed")\n' >"$MATCH_STUB/worktree_in_use.py"
crash_rc=0
IN_USE_LIB_DIR="$MATCH_STUB" in_use_match_source "$MATCH_STUB/report.json" "$MATCH_STUB" >/dev/null 2>&1 || crash_rc=$?
assert_eq "in-use matcher crash: reads as check failed (2), never as no match (1)" "2" "$crash_rc"
printf 'raise SystemExit(0)\n' >"$MATCH_STUB/worktree_in_use.py"
none_rc=0
IN_USE_LIB_DIR="$MATCH_STUB" in_use_match_source "$MATCH_STUB/report.json" "$MATCH_STUB" >/dev/null 2>&1 || none_rc=$?
assert_eq "in-use matcher with no match: returns 1" "1" "$none_rc"

if [[ $(uname -s) == Linux ]]; then
  UNDUMP_DIR="$TEST_TMPDIR/non-dumpable"
  UNDUMP_ARG="$TEST_TMPDIR/non-dumpable-arg"
  mkdir -p "$UNDUMP_DIR" "$UNDUMP_ARG"
  (cd "$UNDUMP_DIR" && exec python3 -I -c 'import ctypes, sys, time; PR_SET_DUMPABLE = 4; ctypes.CDLL(None).prctl(PR_SET_DUMPABLE, 0, 0, 0, 0); time.sleep(60)' "$UNDUMP_ARG") &
  UNDUMP_PID=$!
  for _ in $(seq 50); do
    [[ -e "/proc/$UNDUMP_PID/environ" && ! -O "/proc/$UNDUMP_PID/environ" ]] && break
    sleep 0.1
  done
  UNDUMP_RPT="$TEST_TMPDIR/non-dumpable-report.json"
  undump_rc=0
  WORKTREE_IN_USE_CLAUDE_DIR="$EMPTY_CODEX" WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" \
    in_use_collect_report "$UNDUMP_RPT" 120 "" /proc "$NOW_BASE" || undump_rc=$?
  undump_verify=0
  undump_notes="$(in_use_verify_report "$UNDUMP_RPT" 2>&1 >/dev/null)" || undump_verify=$?
  assert_eq "non-dumpable owned process: the in-use report stays complete" "0:0" "$undump_rc:$undump_verify"
  undump_named=no
  [[ "$undump_notes" == *"in-use: partly checked: processes: pid $UNDUMP_PID "*"non-dumpable"* ]] && undump_named=yes
  assert_eq "non-dumpable owned process: the run names the process it could only partly check" yes "$undump_named"
  assert_eq "non-dumpable owned process: a path in its arguments is still in use" "processes" \
    "$(in_use_match_source "$UNDUMP_RPT" "$UNDUMP_ARG")"
  kill "$UNDUMP_PID" 2>/dev/null
  wait "$UNDUMP_PID" 2>/dev/null
fi

decide_with() {
  (
    # shellcheck source=lib/worktree-reap-decide.sh
    source "$SCRIPT_DIR/lib/worktree-reap-decide.sh"
    declare -A FACT=()
    local kv
    for kv in "$@"; do FACT["wt|${kv%%=*}"]="${kv#*=}"; done
    decide wt 1
    printf '%s\n' "$DECISION"
  )
}
AGED_UNKNOWN=(held=no open_pr=no stale_aged=yes detached=no upstream=gone age_ok=yes landed_work=row
  risk=UNKNOWN inprogress=none branch_ok=yes locked=no)
assert_eq "decide: an in-use fact never collected keeps the worktree" "keep in-use-check-failed" \
  "$(decide_with "${AGED_UNKNOWN[@]}" changes=0100)"
assert_eq "decide: an aged dirty unknown-work row with in_use=no is force-removed" "remove aged-force" \
  "$(decide_with "${AGED_UNKNOWN[@]}" in_use=no changes=0100)"
assert_eq "decide: an aged row whose change counts are unknown (worker result missing) is kept" "keep unknown" \
  "$(decide_with "${AGED_UNKNOWN[@]}" in_use=no changes='????')"
PUSHED_UNLANDED=(held=no open_pr=no detached=no age_ok=yes landed_work=row risk=ok inprogress=none branch_ok=yes
  locked=no in_use=no changes=0000 carried_rc=0 held_files_rc=0)
assert_eq "decide: a clean pushed-unlanded worktree whose remote branch exists is kept until worktree_stale_days" \
  "keep pushed-unlanded" "$(decide_with "${PUSHED_UNLANDED[@]}" upstream=present stale_aged=no)"
assert_eq "decide: a clean pushed-unlanded worktree past worktree_stale_days is removed" "remove landed" \
  "$(decide_with "${PUSHED_UNLANDED[@]}" upstream=present stale_aged=yes)"
assert_eq "decide: a clean pushed-unlanded worktree whose remote branch is gone is removed" "remove landed" \
  "$(decide_with "${PUSHED_UNLANDED[@]}" upstream=gone stale_aged=no)"

WIN_SHIM="$TEST_TMPDIR/win-shim"
WIN_ROOT="$TEST_TMPDIR/win-root"
mkdir -p "$WIN_SHIM" "$WIN_ROOT"
printf '#!/usr/bin/env bash\necho MINGW64_NT-10.0-26100\n' >"$WIN_SHIM/uname"
printf '#!/usr/bin/env bash\nexit 0\n' >"$WIN_SHIM/powershell.exe"
# shellcheck disable=SC2016 # the shim's own expansion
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
