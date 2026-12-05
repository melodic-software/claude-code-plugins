#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-bash-parse.sh
source "$LIB_DIR/hook-bash-parse.sh"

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

dec=""
hook::ansi_c_decode_to dec 'a\nb%s'
if [[ "$dec" == $'a\nb%s' ]]; then ok "ansi_c_decode_to decodes safely with % literals"; else fail "ansi_c_decode_to: $dec"; fi

segs=()
collect() { segs+=("$*"); }
hook::bash_parse_segments 'echo "hi" && git status >out.txt' collect
if [[ "${#segs[@]}" -eq 2 && "${segs[0]}" == "echo hi" && "${segs[1]}" == "git status" ]]; then
  ok "bash_parse_segments splits pipeline/chain segments"
else
  fail "bash_parse_segments: ${segs[*]}"
fi

rc=0
out=$(hook::bash_parse_segments 'echo (' collect 2>&1) || rc=$?
if [[ "$rc" -eq 2 && "$out" == BLOCKED:* ]]; then
  ok "bash_parse_segments fails closed on syntax error"
else
  fail "bash_parse_segments syntax error: rc=$rc out=$out"
fi

rc=0
hook::bash_parse_segments_shfmt 'echo (' collect 1 >/dev/null 2>&1 || rc=$?
if [[ "$rc" -eq 1 ]]; then ok "bash_parse_segments_shfmt soft mode returns 1"; else fail "soft mode rc=$rc"; fi

rc=0
hook::bash_parse_segments_shfmt 'echo !(foo)' collect 1 >/dev/null 2>&1 || rc=$?
if [[ "$rc" -eq 1 ]]; then ok "bash_parse_segments_shfmt soft mode returns 1 on extglob"; else fail "soft mode extglob rc=$rc"; fi

rc=0
HOOK_BPS_MAX_PARSES=0 hook::bash_parse_segments_shfmt 'echo ok' collect 1 >/dev/null 2>&1 || rc=$?
if [[ "$rc" -eq 1 ]]; then ok "bash_parse_segments_shfmt soft mode returns 1 on max parses"; else fail "soft mode max parses rc=$rc"; fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
