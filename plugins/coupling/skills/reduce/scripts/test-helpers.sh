# shellcheck shell=bash

export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected: $2, actual: $3"; fi
}
assert_exit() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected exit $2, got $3"; fi
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "expected to contain: $3" ;;
  esac
}
assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "unexpected substring: $3" ;;
    *) pass "$1" ;;
  esac
}
host_path() { cygpath -m "$1" 2>/dev/null || printf '%s' "$1"; }
put() {
  local fx="$1" rel="$2"
  shift 2
  mkdir -p "$(dirname "$fx/$rel")"
  printf '%s\n' "$@" >"$fx/$rel"
}
row() { printf '%s\n' "$2" | awk -F'\t' -v k="$1" '$1 == k' || true; }
row_count() { if [[ -z "$1" ]]; then echo 0; else printf '%s\n' "$1" | wc -l | tr -d ' '; fi; }
require_python3() {
  if ! python3 -c '' >/dev/null 2>&1; then
    echo "SKIP: python3 not installed" >&2
    exit 0
  fi
}
finish_suite() {
  echo
  echo "$1: $((CASE_NUM - FAILED)) passed, $FAILED failed${SKIPPED:+, $SKIPPED skipped}"
  if [[ "$FAILED" -gt 0 ]]; then
    echo "$1: $FAILED of $CASE_NUM FAILED" >&2
    exit 1
  fi
  echo "$1: all $CASE_NUM passed"
}
