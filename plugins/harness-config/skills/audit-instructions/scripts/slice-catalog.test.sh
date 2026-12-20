#!/usr/bin/env bash
# test-scope: plugins/harness-config/skills/audit-instructions/scripts/slice-catalog.py plugins/harness-config/skills/audit-instructions/reference/criteria.md
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
SCRIPT="$DIR/slice-catalog.py"
CATALOG="$DIR/../reference/criteria.md"

CASE_NUM=0
FAILED=0
pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  %s\n' "$1" "$2"
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "expected to contain [$3]" ;;
  esac
}
assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "expected NOT to contain [$3]" ;;
    *) pass "$1" ;;
  esac
}

mem_slice="$(python3 "$SCRIPT" --catalog "$CATALOG" --surface CLAUDE.md --target-model opus-5-5)"
assert_not_contains "memory slice excludes I1" "$mem_slice" "### I1:"
assert_not_contains "memory slice excludes I5" "$mem_slice" "### I5:"
assert_not_contains "memory slice excludes I13 (non-memory)" "$mem_slice" "### I13:"
assert_not_contains "memory slice excludes I15 (pairwise B2)" "$mem_slice" "### I15:"
assert_not_contains "memory slice excludes I16 (OPINION off by default)" "$mem_slice" "### I16:"
assert_not_contains "memory slice excludes I33 (skill-only)" "$mem_slice" "### I33:"
assert_not_contains "memory slice excludes I40 (agent-only)" "$mem_slice" "### I40:"
assert_not_contains "memory slice excludes I36 (sonnet-5-5 only)" "$mem_slice" "### I36:"
assert_not_contains "memory slice excludes I43 (fable-5-2 only)" "$mem_slice" "### I43:"
assert_contains "memory slice includes I6" "$mem_slice" "### I6:"
assert_contains "memory slice includes I35 (opus-5-5)" "$mem_slice" "### I35:"
assert_contains "memory slice preserves preamble Deletion tiers policy" "$mem_slice" "### Deletion tiers"
assert_contains "memory slice preserves trailing Stopping condition even when I43 is excluded" "$mem_slice" "## Stopping condition"
assert_contains "memory slice preserves trailing Output format" "$mem_slice" "## Output format"

skill_slice="$(python3 "$SCRIPT" --catalog "$CATALOG" --surface plugins/demo/skills/run/SKILL.md --target-model opus-5-5)"
assert_contains "skill slice includes I1 (non-memory partition)" "$skill_slice" "### I1:"
assert_contains "skill slice includes I13 (non-memory)" "$skill_slice" "### I13:"
assert_contains "skill slice includes I33 (skill-only)" "$skill_slice" "### I33:"
assert_not_contains "skill slice excludes I40 (agent-only)" "$skill_slice" "### I40:"
assert_not_contains "skill slice excludes I43 (memory-only)" "$skill_slice" "### I43:"
assert_not_contains "skill slice excludes I15 (pairwise B2)" "$skill_slice" "### I15:"

ver_slice="$(python3 "$SCRIPT" --catalog "$CATALOG" --checks I6,I10)"
assert_contains "verifier slice includes I6" "$ver_slice" "### I6:"
assert_contains "verifier slice includes I10" "$ver_slice" "### I10:"
assert_not_contains "verifier slice excludes uncited I8" "$ver_slice" "### I8:"
assert_contains "verifier slice preserves Deletion tiers policy" "$ver_slice" "### Deletion tiers"
assert_contains "verifier slice preserves Stopping condition" "$ver_slice" "## Stopping condition"

op_slice="$(python3 "$SCRIPT" --catalog "$CATALOG" --surface CLAUDE.md --opinion)"
assert_contains "--opinion includes I16" "$op_slice" "### I16:"

reduction="$(python3 "$SCRIPT" --catalog "$CATALOG" --surface CLAUDE.md --target-model opus-5-5 --json-stats | python3 -c 'import json,sys; d=json.load(sys.stdin); print("ok" if d["sliced_bytes"] < d["full_bytes"] and d["reduction_ratio"] > 0.1 else "bad")')"
if [[ "$reduction" == "ok" ]]; then
  pass "slicing meaningfully reduces catalog bytes for memory-layer lanes"
else
  fail "slicing meaningfully reduces catalog bytes for memory-layer lanes" "got $reduction"
fi

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
