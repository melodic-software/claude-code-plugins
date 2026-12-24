# shellcheck shell=bash

# shellcheck source=./test-helpers.sh
source "${BASH_SOURCE[0]%/*}/test-helpers.sh"

capture() {
  python3 "${SUT:?}" "$@" >"${WORK:?}/stdout" 2>"$WORK/stderr"
}

run() {
  local expected="$1" label="$2" want_err=""
  shift 2
  if [[ "${1:-}" == --err ]]; then
    want_err="$2"
    shift 2
  fi
  local err actual
  capture "$@"
  actual=$?
  err="$(cat "$WORK/stderr")"
  if [[ "$actual" -ne "$expected" ]]; then
    fail "$label: expected exit $expected, got $actual: $err"
  elif [[ -n "$want_err" && "$err" != *"$want_err"* ]]; then
    fail "$label: stderr lacks '$want_err': $err"
  else
    pass "$label (exit $actual)"
  fi
}

expect_out() {
  local out
  out="$(cat "$WORK/stdout")"
  if [[ "$out" == "$2" ]]; then
    pass "$1"
  else
    fail "$1: want '$2', got '$out'"
  fi
}

finish_cases() {
  local total=$((passes + fails))
  if [[ "$fails" -eq 0 ]]; then
    printf '\nAll %d cases passed.\n' "$total"
    exit 0
  fi
  printf '\n%d of %d case(s) failed.\n' "$fails" "$total" >&2
  exit 1
}
