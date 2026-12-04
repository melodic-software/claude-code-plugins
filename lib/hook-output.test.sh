#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-output.sh
source "$LIB_DIR/hook-output.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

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

if CLAUDE_PLUGIN_OPTION_DEMO_ENABLED=false hook::is_enabled DEMO; then
  fail "is_enabled should return 1 when false"
else
  ok "is_enabled reads CLAUDE_PLUGIN_OPTION_<NAME>_ENABLED"
fi

out=$(hook::emit_channels "PreToolUse" "ctx" "msg")
if [[ "$out" == '{"hookSpecificOutput":{"hookEventName":"PreToolUse","additionalContext":"ctx"},"systemMessage":"msg"}' ]]; then
  ok "emit_channels emits hookSpecificOutput and systemMessage"
else
  fail "emit_channels: $out"
fi

export CLAUDE_PLUGIN_DATA="$WORK/data"
mkdir -p "$CLAUDE_PLUGIN_DATA"
payload='{"session_id":"s1","agent_id":"a1"}'
if hook::notice_once "demo-key" "$payload" && ! hook::notice_once "demo-key" "$payload"; then
  ok "notice_once suppresses repeat notices for same session+agent"
else
  fail "notice_once failed"
fi

if hook::once_per_file "k" "$payload" "$WORK/f1" && ! hook::once_per_file "k" "$payload" "$WORK/f1"; then
  ok "once_per_file suppresses repeat per-file notice"
else
  fail "once_per_file failed"
fi

taken="" ft=""
hook::ctx_reset
hook::ctx_append "line1"
hook::ctx_append "line2"
hook::ctx_take_to taken
if [[ "$taken" == $'line1\nline2' ]]; then ok "ctx_append and ctx_take_to buffer and flush"; else fail "ctx_take_to: $taken"; fi

hook::findings_to ft "h:" $'1:1 E1 a\n2:2 E2 b' --max 1 --more "more"
if [[ "$ft" == *"... and 1 more (more)"* ]]; then ok "findings_to caps output and appends overflow"; else fail "findings_to: $ft"; fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
