# shellcheck shell=bash

FAILED=0
CASE_NUM=0
pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'ok %d - %s\n' "$CASE_NUM" "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'not ok %d - %s\n' "$CASE_NUM" "$1"
  if [[ -n "${2:-}" ]]; then printf '  %s\n' "$2"; fi
}
check() {
  local name="$1"
  shift
  if "$@"; then pass "$name"; else fail "$name" "${DETAIL:-}"; fi
}
check_out() {
  DETAIL="out: $OUT"
  check "$@"
}
capture_in() {
  local dir="$1" capture="${TEST_TMPDIR:?}"
  shift
  (cd "$dir" && "$@") >"$capture/out" 2>"$capture/err"
  RC=$?
  OUT="$(<"$capture/out")"
  ERR="$(<"$capture/err")"
  DETAIL="exit $RC; out: $OUT; stderr: $ERR"
}
finish_tap() {
  printf '1..%d\n' "$CASE_NUM"
  if [[ $FAILED -gt 0 ]]; then
    echo "# $FAILED of $CASE_NUM failed"
    exit 1
  fi
}
