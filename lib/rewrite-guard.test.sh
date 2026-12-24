#!/usr/bin/env bash

set -uo pipefail

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

PASS=0
FAIL=0
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}

WORK=$(mktemp -d "${TMPDIR:-/tmp}/rewrite-guard-test-XXXXXX")
trap 'rm -rf "$WORK"' EXIT
export TMPDIR="$WORK/tmp"
mkdir -p "$TMPDIR"

scratch_count() {
  find "$TMPDIR" -type f 2>/dev/null | wc -l | tr -d '[:space:]'
}

expect_scratch() {
  local count
  count="$(scratch_count)"
  if [[ "$count" == "$1" ]]; then ok "$2"; else fail "${3/\%s/$count}"; fi
}
in_guard_shell() {
  bash -c '
  source "$1/hook-output.sh"
  source "$1/rewrite-guard.sh"
  target=$2
  marker=$3
  caller_trap() { trap "touch \"$marker\"" EXIT; }
  begin() { hook::rewrite_guard_begin "$target"; }
  take() { hook::rewrite_take_disclosure "$target" "m"; }
'"$1" _ "$LIB_DIR" "$target" "${2:-}"
}

# shellcheck source=hook-output.sh
source "$LIB_DIR/hook-output.sh"
# shellcheck source=rewrite-guard.sh
source "$LIB_DIR/rewrite-guard.sh"

target="$WORK/target.txt"

printf 'one\n' >"$target"
hook::rewrite_guard_begin "$target"
expect_scratch 1 "begin creates exactly one snapshot in TMPDIR" "begin: expected 1 snapshot in TMPDIR, found %s"

hook::rewrite_take_disclosure "$target" "msg-unchanged"
if [[ -z "$HOOK_REWRITE_MESSAGE" ]]; then
  ok "take on unchanged file yields empty message"
else
  fail "take on unchanged file yielded '$HOOK_REWRITE_MESSAGE'"
fi
expect_scratch 0 "take releases the snapshot (unchanged path)" "take left %s file(s) behind (unchanged path)"
if [[ "$HOOK_REWRITE_CHANGED" == "false" ]]; then
  ok "take on unchanged file sets the changed verdict to false"
else
  fail "take on unchanged file set HOOK_REWRITE_CHANGED='$HOOK_REWRITE_CHANGED'"
fi

hook::rewrite_guard_begin "$target"
if [[ -z "$HOOK_REWRITE_CHANGED" ]]; then
  ok "begin resets the changed verdict to unknown"
else
  fail "begin left HOOK_REWRITE_CHANGED='$HOOK_REWRITE_CHANGED'"
fi
printf 'two\n' >"$target"
hook::rewrite_take_disclosure "$target" "msg-changed"
if [[ "$HOOK_REWRITE_MESSAGE" == "msg-changed" ]]; then
  ok "take on changed file yields the message"
else
  fail "take on changed file yielded '$HOOK_REWRITE_MESSAGE'"
fi
if [[ "$HOOK_REWRITE_CHANGED" == "true" ]]; then
  ok "take on changed file sets the changed verdict to true"
else
  fail "take on changed file set HOOK_REWRITE_CHANGED='$HOOK_REWRITE_CHANGED'"
fi
expect_scratch 0 "take releases the snapshot (changed path)" "take left %s file(s) behind (changed path)"

hook::rewrite_take_disclosure "$target" "msg-again"
if [[ -z "$HOOK_REWRITE_MESSAGE" ]]; then
  ok "second take resets the message (destructive read)"
else
  fail "second take yielded '$HOOK_REWRITE_MESSAGE'"
fi
if [[ "$HOOK_REWRITE_CHANGED" == "true" ]]; then
  ok "second take keeps the first take's changed verdict"
else
  fail "second take reset HOOK_REWRITE_CHANGED to '$HOOK_REWRITE_CHANGED'"
fi

HOOK_REWRITE_CHANGED=""
hook::rewrite_take_disclosure "$target" "msg-never-armed"
if [[ -z "$HOOK_REWRITE_MESSAGE" && "$HOOK_REWRITE_CHANGED" == "false" ]]; then
  ok "take without begin yields empty message and a false verdict"
else
  fail "take without begin yielded message='$HOOK_REWRITE_MESSAGE' changed='$HOOK_REWRITE_CHANGED'"
fi

printf 'three\n' >"$target"
in_guard_shell 'begin; exit 0'
expect_scratch 0 "exit without take leaks no snapshot (EXIT trap)" "exit without take left %s file(s) behind"

in_guard_shell 'begin; exit 4'
expect_scratch 0 "non-zero exit without take leaks no snapshot" "non-zero exit left %s file(s) behind"

printf 'chain\n' >"$target"
marker="$WORK/prev-trap-ran"
in_guard_shell 'caller_trap; begin; exit 0' "$marker"
if [[ -f "$marker" ]]; then
  ok "caller's prior EXIT trap still runs after begin (chained)"
else
  fail "caller's prior EXIT trap was clobbered by begin"
fi
expect_scratch 0 "chained exit still releases the snapshot" "chained exit left %s file(s) behind"
rm -f "$marker"

in_guard_shell 'caller_trap; begin; take; begin; exit 0' "$marker"
if [[ -f "$marker" && "$(scratch_count)" == "0" ]]; then
  ok "second begin keeps the chain intact (caller trap ran, nothing leaked)"
else
  fail "second begin broke the chain (marker=$([[ -f "$marker" ]] && echo yes || echo no), left $(scratch_count))"
fi
rm -f "$marker"

hook::rewrite_guard_begin "$WORK/does-not-exist"
expect_scratch 0 "failed snapshot leaves no orphan mktemp file" "failed snapshot left %s file(s) behind"
printf 'four\n' >"$target"
hook::rewrite_take_disclosure "$target" "msg-inert"
if [[ -z "$HOOK_REWRITE_MESSAGE" ]]; then
  ok "take after failed snapshot yields empty message (inert guard)"
else
  fail "take after failed snapshot yielded '$HOOK_REWRITE_MESSAGE'"
fi
if [[ -z "$HOOK_REWRITE_CHANGED" ]]; then
  ok "take after failed snapshot leaves the changed verdict unknown"
else
  fail "take after failed snapshot set HOOK_REWRITE_CHANGED='$HOOK_REWRITE_CHANGED'"
fi

hook::rewrite_guard_begin "$target"
printf 'five\n' >"$target"
out=$(hook::rewrite_disclose PostToolUse "$target" "disclose-msg")
if command -v jq >/dev/null 2>&1; then
  if printf '%s' "$out" | jq -se 'length == 1 and .[0].systemMessage == "disclose-msg" and (.[0] | has("hookSpecificOutput") | not)' >/dev/null; then
    ok "disclose emits one systemMessage-only document"
  else
    fail "disclose output malformed: $out"
  fi
else
  if [[ "$out" == *disclose-msg* ]]; then
    ok "disclose emits the message (jq absent; string check)"
  else
    fail "disclose emitted nothing"
  fi
fi

hook::rewrite_guard_begin "$target"
out=$(hook::rewrite_disclose PostToolUse "$target" "should-not-appear")
if [[ -z "$out" ]]; then
  ok "disclose emits nothing on an unchanged file"
else
  fail "disclose emitted on an unchanged file: $out"
fi

hook::rewrite_guard_begin "$target"
printf 'remembered\n' >"$target"
hook::rewrite_take_disclosure "" "msg-remembered"
if [[ "$HOOK_REWRITE_MESSAGE" == "msg-remembered" && "$HOOK_REWRITE_CHANGED" == "true" ]]; then
  ok "an empty file argument compares against the file begin was given"
else
  fail "empty file argument yielded message='$HOOK_REWRITE_MESSAGE' changed='$HOOK_REWRITE_CHANGED'"
fi
expect_scratch 0 "take releases the snapshot (remembered-file path)" "take left %s file(s) behind (remembered-file path)"
hook::rewrite_guard_begin "$target"
hook::rewrite_take_disclosure "" "msg-remembered-unchanged"
if [[ -z "$HOOK_REWRITE_MESSAGE" && "$HOOK_REWRITE_CHANGED" == "false" ]]; then
  ok "an empty file argument on an unchanged file yields no message"
else
  fail "empty file argument, unchanged: message='$HOOK_REWRITE_MESSAGE' changed='$HOOK_REWRITE_CHANGED'"
fi

hook::rewrite_guard_begin "$target"
printf 'six\n' >"$target"
hook::rewrite_take_disclosure "$target" "compose-msg"
out=$(hook::emit_channels PostToolUse "some findings" "$HOOK_REWRITE_MESSAGE")
if command -v jq >/dev/null 2>&1; then
  if printf '%s' "$out" | jq -se 'length == 1 and .[0].systemMessage == "compose-msg" and .[0].hookSpecificOutput.additionalContext == "some findings"' >/dev/null; then
    ok "take + emit_channels compose both channels into one document"
  else
    fail "composed output malformed: $out"
  fi
elif [[ "$out" == *compose-msg* && "$out" == *"some findings"* ]]; then
  ok "take + emit_channels emit both channels (jq absent; string check)"
else
  fail "take + emit_channels lost a channel: $out"
fi

echo
echo "rewrite-guard tests: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
