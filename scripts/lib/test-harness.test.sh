#!/usr/bin/env bash
# test-scope: scripts/*.test.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HARNESS="$SELF_DIR/test-harness.sh"
REPO_ROOT="$(cd "$SELF_DIR/../.." && pwd)"

# shellcheck source=test-harness.sh
. "$HARNESS"

_self_pass=0
_self_fail=0

self_ok() {
  _self_pass=$((_self_pass + 1))
  ok "$@"
}

self_fail() {
  _self_fail=$((_self_fail + 1))
  fail "$@"
}

run_child() {
  out="$(bash -c "$1" 2>&1)" && rc=0 || rc=$?
}

expect_child() {
  local label="$1" want_rc="$2" needle
  run_child "$3"
  shift 3
  if [[ "$rc" -ne "$want_rc" ]]; then
    self_fail "$label: expected rc=$want_rc, got rc=$rc out='$out'"
    return
  fi
  for needle in "$@"; do
    if [[ "$out" != *"$needle"* ]]; then
      self_fail "$label: output lacks '$needle': '$out'"
      return
    fi
  done
  self_ok "$label"
}

if bash "$HARNESS" >/dev/null 2>&1; then
  self_fail "executing the library exited 0"
else
  rc=$?
  if [[ "$rc" -eq 2 ]]; then
    self_ok "executing the library exits 2"
  else
    self_fail "executing the library exited $rc, expected 2"
  fi
fi

expect_child "a recorded failure plus report exits non-zero" 1 "
  . \"$HARNESS\"
  fail \"recorded failure\"
  test_harness::report
" "FAIL: recorded failure" "PASS=0 FAIL=1"

expect_child "an all-pass suite exits 0 with PASS=1 FAIL=0" 0 "
  . \"$HARNESS\"
  ok \"one pass\"
  test_harness::report
" "ok: one pass" "PASS=1 FAIL=0"

expect_child "mixed pass/fail reports PASS=2 FAIL=1 and exits non-zero" 1 "
  . \"$HARNESS\"
  ok \"a\"
  fail \"b\"
  ok \"c\"
  test_harness::report
" "PASS=2 FAIL=1"

expect_child "a pre-source cleanup trap still runs and does not let a recorded failure exit 0" 1 "
  trap 'echo CLEANUP_BEFORE' EXIT
  . \"$HARNESS\"
  fail \"recorded failure\"
  test_harness::report
" "FAIL: recorded failure" "PASS=0 FAIL=1" "CLEANUP_BEFORE"

expect_child "a post-source cleanup trap still runs and does not defeat the exit contract" 1 "
  . \"$HARNESS\"
  trap 'echo CLEANUP_AFTER' EXIT
  fail \"recorded failure\"
  test_harness::report
" "FAIL: recorded failure" "PASS=0 FAIL=1" "CLEANUP_AFTER"

expect_child "a message containing printf format specifiers is printed verbatim" 1 "
  . \"$HARNESS\"
  ok \"%s %d %q\"
  fail \"%s %d %q\"
  test_harness::report
" 'ok: %s %d %q' 'FAIL: %s %d %q' "PASS=1 FAIL=1"

expect_child "counters accumulate correctly across repeated calls" 1 "
  . \"$HARNESS\"
  ok \"a\"
  ok \"b\"
  fail \"c\"
  ok \"d\"
  test_harness::report
  ok \"e\"
  fail \"f\"
  test_harness::report
" "PASS=3 FAIL=1" "PASS=4 FAIL=2"

expect_child "a suite with no assertions at all exits 0" 0 "
  . \"$HARNESS\"
  test_harness::report
" "PASS=0 FAIL=0"

expect_child "re-sourcing preserves a previously recorded failure and exits non-zero" 1 "
  . \"$HARNESS\"
  fail \"recorded failure\"
  . \"$HARNESS\"
  test_harness::report
" "FAIL: recorded failure" "PASS=0 FAIL=1"

last_code_line() {
  local f="$1"
  awk '
    { gsub(/\r$/, "") }
    /^[[:space:]]*#/ { next }
    /^[[:space:]]*$/ { next }
    { last=$0 }
    END { print last }
  ' "$f"
}

sources_harness() {
  grep -qE 'lib/test-harness\.sh|source=test-harness\.sh' "$1"
}

shopt -s nullglob
missing=()
for f in "$REPO_ROOT"/scripts/*.test.sh "$REPO_ROOT"/scripts/lib/*.test.sh; do
  sources_harness "$f" || continue
  if [[ "$f" -ef "${BASH_SOURCE[0]}" ]]; then
    continue
  fi
  last="$(last_code_line "$f")"
  if [[ "$last" != "test_harness::report" ]]; then
    missing+=("${f#"$REPO_ROOT"/}:$last")
  fi
done

if ((${#missing[@]} == 0)); then
  self_ok "every suite that sources the harness ends with test_harness::report"
else
  self_fail "sourcer(s) missing trailing test_harness::report: ${missing[*]}"
fi

test_harness::report
report_rc=$?
if ((_self_fail > 0)); then
  exit 1
fi
exit "$report_rc"
