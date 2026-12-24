# shellcheck shell=bash

FAILED=0
CASE_NUM=0
SKIPPED=0

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
skip() {
  SKIPPED=$((SKIPPED + 1))
  printf 'SKIP (host: %s): %s\n' "$2" "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3" >&2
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
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$3" "$2"; fi
}
finish_cases() {
  local expected="$1" mismatch_note="${2:-}" total=$((CASE_NUM + SKIPPED)) rc=0
  echo
  if [[ "$total" -ne "$expected" ]]; then
    rc=1
    printf 'CASE COUNT MISMATCH: ran %d cases (%d pass/fail + %d host skip), expected %d.\n' \
      "$total" "$CASE_NUM" "$SKIPPED" "$expected" >&2
    if [[ -n "$mismatch_note" ]]; then printf '%s\n' "$mismatch_note" >&2; fi
  fi
  if [[ "$FAILED" -ne 0 ]]; then
    rc=1
    echo "$FAILED of $CASE_NUM cases FAILED, $SKIPPED host skip(s)"
  elif [[ "$rc" -eq 0 ]]; then
    echo "All $CASE_NUM cases passed, $SKIPPED host skip(s)"
  fi
  exit "$rc"
}
make_failing_ls_files_git() {
  local dir="$1" real_git
  real_git="$(command -v git)"
  mkdir -p "$dir"
  cat >"$dir/git" <<STUB
#!/usr/bin/env bash
for a in "\$@"; do
  if [[ "\$a" == "ls-files" ]]; then
    echo "fatal: stubbed ls-files failure" >&2
    exit 128
  fi
done
exec "$real_git" "\$@"
STUB
  chmod +x "$dir/git"
}
