#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-stdin.sh
source "$LIB_DIR/hook-stdin.sh"

PASS=0
FAIL=0
ok() {
  PASS=$((PASS + 1))
  printf 'ok: %s\n' "$1"
}
fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL: %s\n' "$*" >&2
}

rt_min="" rt_ok="" slice="" count="" buf=""
CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT=0.000001 hook::resolve_read_timeout_to rt_min
if [[ "$rt_min" == "2" ]]; then ok "resolve_read_timeout_to rejects sub-minimum timeout"; else fail "resolve_read_timeout_to: $rt_min"; fi

CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT=4 hook::resolve_read_timeout_to rt_ok
hook::resolve_read_slice_to "$rt_ok" slice count
if [[ "$rt_ok" == "4" && "$slice" == "1.000" && "$count" == "4" ]]; then
  ok "resolve_read_slice_to slices 4s into 4x1.000s"
else
  fail "resolve_read_slice_to: $rt_ok $slice $count"
fi

hook::buffer_stdin_to buf '.tool_name' <<<'{"tool_name":"Bash","tool_input":{"command":"ls"}}'
if [[ "${HOOK_JQ_FIELDS[0]}" == "Bash" && "$buf" == *'"tool_name":"Bash"'* ]]; then
  ok "buffer_stdin_to reads JSON and extracts fields"
else
  fail "buffer_stdin_to failed: ${HOOK_JQ_FIELDS[*]}"
fi

rc=0
hook::buffer_stdin_to bad <<<'{"tool_name":' 2>/dev/null || rc=$?
if [[ "$rc" -eq 3 ]]; then ok "buffer_stdin_to returns 3 on truncated JSON"; else fail "truncated JSON rc=$rc"; fi

rc=0
hook::buffer_stdin_to empty <<<'' 2>/dev/null || rc=$?
if [[ "$rc" -eq 1 ]]; then ok "buffer_stdin_to returns 1 on empty stdin"; else fail "empty stdin rc=$rc"; fi

rc=0
hook::buffer_stdin_to empty </dev/null 2>/dev/null || rc=$?
if [[ "$rc" -eq 1 ]]; then ok "a closed stdin with no bytes is a skip (rc 1)"; else fail "closed empty stdin rc=$rc, want 1"; fi

STALL_MSG="BLOCKED: hook stdin timed out before a complete JSON payload arrived."
rc=0
err=$(CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT=0.2 hook::buffer_stdin_to stalled < <(sleep 1) 2>&1) || rc=$?
if [[ "$rc" -eq 2 && "$err" == *"$STALL_MSG"* ]]; then
  ok "a stdin that stays open and sends no byte is denied (rc 2, timeout message)"
else
  fail "stalled stdin with no bytes: rc=$rc stderr=$err, want rc 2 and the timeout message"
fi

rc=0
err=$(CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT=0.2 hook::buffer_stdin_to stalled < <(
  printf '{"tool_name":'
  sleep 1
) 2>&1) || rc=$?
if [[ "$rc" -eq 2 && "$err" == *"$STALL_MSG"* ]]; then
  ok "a stdin that stalls after a partial payload is denied (rc 2, timeout message)"
else
  fail "stall after some bytes: rc=$rc stderr=$err, want rc 2 and the timeout message"
fi

if bash -c '
  set -euo pipefail
  source "$1/hook-stdin.sh"
  source "$1/hook-bash-parse.sh"
  source "$1/hook-output.sh"
  source "$1/hook-shell-words.sh"
  source "$1/hook-lifecycle.sh"
  HOOK_BPS_FAIL_OPEN=1
  hook::ctx_append "kept"
  source "$1/hook-stdin.sh"
  source "$1/hook-bash-parse.sh"
  source "$1/hook-output.sh"
  source "$1/hook-shell-words.sh"
  source "$1/hook-lifecycle.sh"
  out=""
  hook::ctx_take_to out
  [[ "$HOOK_BPS_FAIL_OPEN" == "1" && "$out" == "kept" ]]
' _ "$LIB_DIR"; then
  ok "re-sourcing focused modules preserves state and readonly vars"
else
  fail "re-sourcing focused modules collided or reset state"
fi

if bash -c '
  set -euo pipefail
  source "$1/hook-stdin.sh"
  [[ "$HOOK_STDIN_READ_TIMEOUT_MIN_MICROS" == "10" ]] &&
    [[ "$(declare -p HOOK_STDIN_READ_TIMEOUT_MIN_MICROS)" == "declare -r "* ]]
' _ "$LIB_DIR"; then
  ok "HOOK_STDIN_READ_TIMEOUT_MIN_MICROS=10 is readonly"
else
  fail "HOOK_STDIN_READ_TIMEOUT_MIN_MICROS readonly check failed"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
