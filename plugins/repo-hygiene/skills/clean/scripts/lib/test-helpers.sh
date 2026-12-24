# shellcheck shell=bash

[[ -n "${_CLEAN_TEST_HELPERS_LOADED:-}" ]] && return 0
readonly _CLEAN_TEST_HELPERS_LOADED=1

_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/repo-hygiene/lib/gh-seam-test-helpers.sh
source "${_sd%/*/*/*/*}/lib/gh-seam-test-helpers.sh"
unset _sd

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

: "${FAILED:=0}"
: "${CASE_NUM:=0}"

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: [%d] %s\n' "$CASE_NUM" "$1"
}

fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

_fail_with() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — %s\n' "$CASE_NUM" "$1" "$2" >&2
  FAILED=$((FAILED + 1))
}

test_native_path() {
  command -v cygpath >/dev/null 2>&1 && cygpath -m -- "$1" 2>/dev/null && return 0
  printf '%s\n' "$1"
}

skip_case() {
  printf 'SKIP: %s\n' "$1" >&2
}

git_test_init() {
  local dir="$1"
  shift
  git init "$@" "$dir" >/dev/null 2>&1 || return
  git -C "$dir" config user.email t@example.com
  git -C "$dir" config user.name Test
}

git_test_commit() {
  printf '%s\n' "$2" >"$1/$2"
  git -C "$1" add "$2"
  git -C "$1" commit -qm "$3"
}

git_test_publish() {
  git init -q --bare "$2"
  git -C "$1" remote add origin "$2"
  git -C "$1" push -q origin HEAD:main
  git -C "$1" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}

write_pr_list_gh() {
  mkdir -p "$1"
  printf '%s\n' "$2" >"$1/prs.json"
  printf '#!/usr/bin/env bash\ncase "$*" in *pr\\ list*) cat "%s" ;; *) exit 1 ;; esac\n' "$1/prs.json" >"$1/gh"
  chmod +x "$1/gh"
}

assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$2" "$3"; fi
}

assert_exit() {
  if [[ "$3" == "$2" ]]; then
    pass "$1"
  else
    _fail_with "$1" "exit expected $2 got $3"
  fi
}

assert_contains() {
  local detail
  if [[ "$2" == *"$3"* ]]; then
    pass "$1"
  else
    printf -v detail 'expected %q in: %s' "$3" "$2"
    _fail_with "$1" "$detail"
  fi
}

assert_not_contains() {
  local detail
  if [[ "$2" != *"$3"* ]]; then
    pass "$1"
  else
    printf -v detail 'forbidden %q present in: %s' "$3" "$2"
    _fail_with "$1" "$detail"
  fi
}

assert_file_exists() {
  if [[ -f "$2" ]]; then
    pass "$1"
  else
    _fail_with "$1" "expected file $2"
  fi
}

assert_file_absent() {
  if [[ ! -e "$2" && ! -L "$2" ]]; then
    pass "$1"
  else
    _fail_with "$1" "expected absent, found $2"
  fi
}
