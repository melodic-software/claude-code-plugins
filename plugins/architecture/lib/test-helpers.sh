# shellcheck shell=bash

export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

FAILED=0
CASE_NUM=0

init_repo() {
  mkdir -p "$1" || exit 2
  git -C "$1" init --quiet || exit 2
  git -C "$1" config user.email "fixture@example.invalid"
  git -C "$1" config user.name "Fixture"
  git -C "$1" config commit.gpgsign false
}
commit_all() {
  git -C "$1" add -A
  git -C "$1" commit --quiet -m fixture
}

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "expected to contain: $3
  actual: $2" ;;
  esac
}
assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "unexpected substring: $3
  actual: $2" ;;
    *) pass "$1" ;;
  esac
}
assert_equals() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected [$3], got [$2]"; fi
}
assert_sourced_only() {
  local ran rc
  ran="$(bash "$1" 2>&1)"
  rc=$?
  assert_equals "the shared reader is not a command" "$rc" "2"
  assert_contains "the shared reader says it is sourced" "$ran" "sourced"
}
finish_cases() {
  printf '\n%d passed, %d failed\n' "$CASE_NUM" "$FAILED"
  [[ "$FAILED" -eq 0 ]]
}
