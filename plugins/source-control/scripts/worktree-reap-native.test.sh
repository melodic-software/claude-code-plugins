#!/usr/bin/env bash
# test-scope: plugins/source-control/lefthook/lib/automation-conventions-query.jq
# test-scope: plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/worktree-reap-engine.sh plugins/source-control/scripts/worktree-reap-plugin-records.sh plugins/source-control/scripts/lib/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
start_holder() {
  local ps="$TEST_TMPDIR/holder-$1.ps1" ready="$TEST_TMPDIR/holder-$1.ready" i
  printf '%s\n' "\$ErrorActionPreference = 'Stop'" "$2" \
    "New-Item -ItemType File -Path '$(cygpath -w "$ready")' | Out-Null" \
    "\$end = (Get-Date).AddSeconds(120)" \
    "while (-not (Test-Path '$(cygpath -w "$TEST_TMPDIR/holder-$1.stop")') -and (Get-Date) -lt \$end) { Start-Sleep -Milliseconds 200 }" \
    >"$ps"
  powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$(cygpath -w "$ps")" "${@:3}" &
  HOLDER_PID=$!
  for ((i = 0; i < 300; i++)); do
    [[ -e "$ready" ]] && return 0
    sleep 0.1
  done
  return 1
}
stop_holder() {
  touch "$TEST_TMPDIR/holder-$1.stop"
  wait "$HOLDER_PID"
}
win_held_case() {
  local name="$1" what="$2" lines="$3" root="$TEST_TMPDIR/root-$1" run
  landed_root "root-$name" >/dev/null
  mkdir -p "$root/wt/sub"
  HOLD_WT="$(cygpath -w -l "$root/wt")" start_holder "$name" "$lines"
  assert_exit "native Windows ($what): the holder process takes its hold" 0 "$?"
  run="$(
    reap_env bash "$REAP" --root "$root" --no-log --no-pr-proof >/dev/null 2>&1
    latest_run
  )"
  assert_eq "native Windows ($what): the reap keeps the worktree" kept \
    "$(jq -rs '[.[] | select(.type == "worktree")] | .[0].outcome' "$run")"
  run="$(
    reap_env env WORKTREE_REAP_PROC_ROOT="$PROC_OK" bash "$REAP" --root "$root" --no-log --no-pr-proof >/dev/null 2>&1
    latest_run
  )"
  stop_holder "$name"
  case "$(row "$run" "/root-$name/wt")" in
    "remove rename-refused kept" | "${4:-remove rename-refused kept}") pass "native Windows ($what): with /proc showing nothing, the reap keeps the worktree at its rename${4:+ or its recovery write}" ;;
    *) _fail_with "native Windows ($what): with /proc showing nothing, the reap keeps the worktree at its rename${4:+ or its recovery write}" "$(row "$run" "/root-$name/wt")" ;;
  esac
  assert_dir_exists "native Windows ($what): the held worktree stays on disk" "$root/wt"
}
if $is_windows; then
  win_held_case win-cwd "current directory at the worktree root" '[IO.Directory]::SetCurrentDirectory($env:HOLD_WT)'
  win_held_case win-cwd-sub "current directory in a subdirectory" \
    '[IO.Directory]::SetCurrentDirectory((Join-Path $env:HOLD_WT "sub"))'
  win_held_case win-handle "an open file handle" \
    '$held = [IO.File]::Open((Join-Path $env:HOLD_WT "README.md"), "Open", "Read", "ReadWrite")' \
    "keep recovery-failed kept"

  landed_root root-win-cmdline >/dev/null
  ROOT_CMDLINE="$TEST_TMPDIR/root-win-cmdline"
  start_holder win-cmdline '' "$(cygpath -w -l "$ROOT_CMDLINE/wt")"
  assert_exit "native Windows (command line): the holder process starts" 0 "$?"
  RUN_CMDLINE="$(
    reap_env bash "$REAP" --root "$ROOT_CMDLINE" --dry-run --no-log --no-pr-proof >/dev/null 2>&1
    latest_run
  )"
  stop_holder win-cmdline
  assert_eq "native Windows (command line): Win32_Process shows a process naming the worktree, so a dry run keeps it" \
    "keep process-holds kept" "$(row "$RUN_CMDLINE" /root-win-cmdline/wt)"

  landed_root root-win-free >/dev/null
  reap_env bash "$REAP" --root "$TEST_TMPDIR/root-win-free" --no-log --no-pr-proof >/dev/null 2>&1
  assert_eq "native Windows: a landed worktree no process holds is removed" "remove landed removed" \
    "$(row "$(latest_run)" /root-win-free/wt)"

  landed_root root-win-no-proc >/dev/null
  mkdir -p "$TEST_TMPDIR/proc-empty"
  reap_env env WORKTREE_REAP_PROC_ROOT="$TEST_TMPDIR/proc-empty" bash "$REAP" --root "$TEST_TMPDIR/root-win-no-proc" --no-log --no-pr-proof >/dev/null 2>&1
  assert_eq "native Windows: an empty process list keeps the worktree" "keep process-scan kept" \
    "$(row "$(latest_run)" /root-win-no-proc/wt)"
fi
assert_contains "--help keeps 'Windows bash', which the provisioning Windows runner checks before it runs the reap" "$(bash "$REAP" --help 2>&1)" "Windows bash"

[[ $FAILED -eq 0 ]] || exit 1
