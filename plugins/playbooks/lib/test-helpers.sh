# shellcheck shell=bash

# shellcheck source=gh-seam-test-helpers.sh
source "$(dirname "${BASH_SOURCE[0]}")/gh-seam-test-helpers.sh"

FAILED=0
CASE_NUM=0

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$2" "$3"; fi
}
assert_exit() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "exit $2" "exit $3"; fi
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "contains: $3" "$2" ;;
  esac
}
assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "absent: $3" "present" ;;
    *) pass "$1" ;;
  esac
}
assert_nonempty() {
  if [[ -n "$2" ]]; then pass "$1"; else fail "$1" "non-empty" "empty"; fi
}
finish() {
  if ((FAILED)); then
    printf '%d FAILED\n' "$FAILED" >&2
    exit 1
  fi
  printf '%s: all passed\n' "$1"
}

gitf() { git -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }

assert_gh_cool_down() {
  local dir=$1 rc
  shift
  run_under_gh_cool_down "$dir" "$@" >/dev/null 2>&1
  rc=$?
  assert_eq "a live GitHub cool-down: exit 75 and gh goes through lib/gh.sh, not called" "75 absent" \
    "$rc $([[ -e "$dir/gh-called" ]] && echo present || echo absent)"
}

make_text_jq() {
  local jq_bin
  jq_bin=$(command -v jq)
  mkdir -p "$1"
  # shellcheck disable=SC2016 # the fake's own source: its $-expansions run when it does
  {
    printf '#!/usr/bin/env bash\nset -o pipefail\n'
    printf 'if [[ ${1-} == -b ]]; then exec %q "$@"; fi\n' "$jq_bin"
    printf '%q "$@" | awk -v BINMODE=3 '"'"'{ printf "%%s\\r\\n", $0 }'"'"'\n' "$jq_bin"
  } >"$1/jq"
  chmod +x "$1/jq"
}

assert_update_cli() {
  local script=$1 out rc
  out=$(bash "$script" --help 2>&1)
  rc=$?
  assert_exit "--help exits 0" 0 "$rc"
  assert_nonempty "--help emits non-empty stdout" "$out"
  assert_contains "--help mentions --check" "$out" "--check"
  assert_contains "--help mentions --apply" "$out" "--apply"
  assert_contains "--help mentions vendor" "$out" "vendor"

  out=$(bash "$script" -h 2>&1)
  rc=$?
  assert_exit "-h exits 0" 0 "$rc"
  assert_nonempty "-h emits non-empty stdout" "$out"

  out=$(bash "$script" --bogus-flag 2>&1)
  rc=$?
  assert_exit "unknown flag exits 2" 2 "$rc"
  assert_contains "unknown flag mentions expected modes" "$out" "expected"
}
