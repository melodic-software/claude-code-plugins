#!/usr/bin/env bash
set -uo pipefail

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
LIB="$SELF_DIR/skill-budget-test.sh"

# shellcheck source=test-harness.sh
. "$SELF_DIR/test-harness.sh" || exit 2

run_case() {
  local expected_rc="$1" name="$2" snippet="$3"
  shift 3
  local out rc=0
  out="$(
    ROOT="$TMP_ROOT" bash -c '
      set -uo pipefail
      . "$1" || exit 2
      eval "$2"
      test_harness::report
    ' _ "$LIB" "$snippet" 2>&1
  )" || rc=$?
  if ((rc != expected_rc)); then
    bad "$name" "expected rc=$expected_rc, got rc=$rc; output: $out"
    return
  fi
  local needle
  for needle in "$@"; do
    if [[ "$needle" == !* ]]; then
      local forbidden="${needle#!}"
      if [[ "$out" == *"$forbidden"* ]]; then
        bad "$name" "unexpected '$forbidden' in output: $out"
        return
      fi
    elif [[ "$out" != *"$needle"* ]]; then
      bad "$name" "expected '$needle' in output: $out"
      return
    fi
  done
  ok "$name"
}

direct_out="$(bash "$LIB" 2>&1)" && direct_rc=0 || direct_rc=$?
if ((direct_rc == 2)) && [[ "$direct_out" == *"sourced-only"* ]]; then
  ok "direct execution refuses with exit 2"
else
  bad "direct execution guard" "expected rc=2 with sourced-only, got rc=$direct_rc: $direct_out"
fi

printf '1234567890' >"$TMP_ROOT/ten-bytes.md"
printf 'flag --apply-filters and literal a.*b[0-9]+(c|d)$\n' >"$TMP_ROOT/sample.md"

run_case 0 "check_budget passes at exact byte ceiling" \
  'check_budget "ten-bytes.md" 10' \
  'ok: ten-bytes.md (10 B <= 10 B)' 'PASS=1 FAIL=0'

run_case 1 "check_budget fails above ceiling" \
  'check_budget "ten-bytes.md" 9' \
  'FAIL: ten-bytes.md ceiling: 10 B > 9 B' 'PASS=0 FAIL=1'

run_case 1 "check_budget reports missing file distinctly" \
  'check_budget "nope.md" 100' \
  'FAIL: nope.md exists: missing ' 'PASS=0 FAIL=1'

run_case 0 "check_contains matches leading-dash flags and regex metacharacters literally" \
  'check_contains "sample.md" "--apply-filters" "flag"; check_contains "sample.md" '\''a.*b[0-9]+(c|d)$'\'' "regex"' \
  'ok: sample.md keeps flag' 'ok: sample.md keeps regex' 'PASS=2 FAIL=0'

run_case 1 "check_contains reports missing substring on existing file" \
  'check_contains "sample.md" "not-here" "absent rule"' \
  'FAIL: sample.md missing absent rule: expected substring: not-here' 'PASS=0 FAIL=1'

run_case 1 "check_contains reports missing file distinctly without grep error" \
  'check_contains "nope.md" "anything" "some rule"' \
  'FAIL: nope.md missing some rule: missing ' '!expected substring:' '!No such file' 'PASS=0 FAIL=1'

# shellcheck disable=SC2016
run_case 0 "sourcing skill-budget-test.sh twice is idempotent" \
  '. "$1" && check_budget "ten-bytes.md" 10' \
  'ok: ten-bytes.md (10 B <= 10 B)' 'PASS=1 FAIL=0'

test_harness::report
