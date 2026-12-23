#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EVAL="$SCRIPT_DIR/evaluate-schedule-precondition.sh"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

cat >"$TMP" <<'JSON'
{
  "items": [
    {
      "id": "demo",
      "title": "Demo",
      "precondition": {
        "id": "frontier-release-since-last-checked",
        "prompt": "confirm release",
        "requires_operator_confirmation": true
      }
    },
    {
      "id": "agent",
      "title": "Agent-checked",
      "precondition": {
        "id": "frontier-release-since-last-checked",
        "prompt": "read the release notes",
        "requires_operator_confirmation": false
      }
    },
    {
      "id": "plain",
      "title": "Plain"
    },
    {
      "id": "twice",
      "title": "First"
    },
    {
      "id": "twice",
      "title": "Second"
    }
  ]
}
JSON

FAILED=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n' "$1" >&2
}

out="$(bash "$EVAL" "$TMP" plain)"
if [[ "$out" == "no-precondition" ]]; then
  pass "plain row has no precondition"
else
  fail "plain row"
fi

out="$(bash "$EVAL" "$TMP" demo 2>/dev/null)"
rc=$?
if [[ "$rc" -eq 2 ]]; then
  pass "confirmation precondition needs operator"
else
  fail "confirmation precondition exit=$rc"
fi
if [[ "$out" == *"confirm release"* && "$out" == *"needs-confirmation"* ]]; then
  pass "confirmation precondition prints the prompt, then the marker"
else
  fail "confirmation precondition stdout: $out"
fi

out="$(bash "$EVAL" "$TMP" demo --operator-confirmed)"
rc=$?
if [[ "$rc" -eq 0 && "$out" == "met" ]]; then
  pass "operator confirmation satisfies precondition"
else
  fail "confirmed path"
fi

out="$(bash "$EVAL" "$TMP" agent)"
rc=$?
if [[ "$rc" -eq 0 && "$out" == $'read the release notes\nmet' ]]; then
  pass "a precondition with no operator gate prints its prompt, then met"
else
  fail "agent-checked path exit=$rc stdout: $out"
fi

out="$(bash "$EVAL" "$TMP" twice 2>&1)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == "ERROR: more than one schedule row with id=twice" ]]; then
  pass "two rows with one id are refused"
else
  fail "duplicate id exit=$rc output: $out"
fi

out="$(bash "$EVAL" "$TMP" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == "Usage: "* ]]; then
  pass "a missing item id prints the usage"
else
  fail "missing item id exit=$rc output: $out"
fi

if [[ "$FAILED" -eq 0 ]]; then
  exit 0
fi
exit 1
