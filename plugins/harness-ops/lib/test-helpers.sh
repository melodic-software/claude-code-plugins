# shellcheck shell=bash

# A script that sources lib/gh.sh runs gh plainly in CI (RUNNER_TEMP set); suites stub gh on PATH.
export RUNNER_TEMP="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
unset GHX_BIN

# shellcheck disable=SC2034 # each suite's own fail() and footer read it
FAILED=0
CASE_NUM=0

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: [%d] %s\n' "$CASE_NUM" "$1"
}
skip_case() { printf 'SKIP: %s\n' "$1" >&2; }
assert_eq() { if [[ "$3" == "$2" ]]; then pass "$1"; else fail "$1" "$2" "$3"; fi; }
assert_ne() { if [[ "$3" != "$2" ]]; then pass "$1"; else fail "$1" "different from: $2" "$3"; fi; }
assert_exit() { if [[ "$3" == "$2" ]]; then pass "$1"; else fail "$1" "exit $2" "exit $3"; fi; }
assert_contains() { if [[ "$2" == *"$3"* ]]; then pass "$1"; else fail "$1" "contains: $3" "$2"; fi; }
assert_not_contains() { if [[ "$2" != *"$3"* ]]; then pass "$1"; else fail "$1" "absent: $3" "$2"; fi; }

# run_under_gh_cool_down DIR CMD...: runs CMD (a command or function) outside CI with a
# live GitHub cool-down on every pool and DIR/bin/gh recording each call in DIR/gh-called,
# so a script whose gh calls go through lib/gh.sh leaves no DIR/gh-called.
run_under_gh_cool_down() {
  local d=$1 p
  shift
  mkdir -p "$d/state/source-control" "$d/bin"
  for p in core graphql search code_search; do
    printf '%s test\n' "$(($(date -u +%s) + 600))" >"$d/state/source-control/cooldown-$p"
  done
  # shellcheck disable=SC2016 # literal stub text
  printf '#!/bin/sh\necho "$*" >>"%s/gh-called"\n' "$d" >"$d/bin/gh"
  chmod +x "$d/bin/gh"
  (
    unset RUNNER_TEMP GH_TOKEN GITHUB_TOKEN GH_HOST GHX_STATE_DIR GHX_COOLDOWN_FILE
    XDG_STATE_HOME="$d/state" PATH="$d/bin:$PATH" "$@"
  )
}
