# shellcheck shell=bash
# Shared setup for the landed-work test suites; sourced, never run.
# shellcheck disable=SC2034 # the suites read these values
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENGINE="$SCRIPT_DIR/landed-work.sh"

FAILED=0
CASE_NUM=0
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

command -v git >/dev/null 2>&1 || skip_suite "git not available"
command -v jq >/dev/null 2>&1 || skip_suite "jq not installed"

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

mkfixture() {
  local origin work
  origin="$(mktemp -d "$TEST_TMPDIR/originXXXXXX")"
  work="$(mktemp -d "$TEST_TMPDIR/workXXXXXX")"
  {
    git init -q --bare -b main "$origin"
    git init -q -b main "$work"
    git -C "$work" config user.email t@t.t
    git -C "$work" config user.name t
    git -C "$work" config commit.gpgsign false
    git -C "$work" config core.autocrlf false
    printf 'seed\n' >"$work/README.md"
    git -C "$work" add README.md
    git -C "$work" commit -qm init
    git -C "$work" remote add origin "$origin"
    git -C "$work" push -q -u origin main
    git -C "$work" remote set-head origin main
  } >/dev/null 2>&1
  printf '%s' "$work"
}

commit_in() {
  printf '%s\n' "$3" >"$1/$2"
  git -C "$1" add "$2" >/dev/null 2>&1
  git -C "$1" commit -qm "$4" >/dev/null 2>&1
}

row() {
  awk -F'\t' -v pat="$2" 'index($1, pat) { print; exit }' <<<"$1"
}

col() {
  awk -F'\t' -v c="$2" '{ print $c; exit }' <<<"$1"
}

C_BRANCH=2
C_UNPUSHED=4
C_LANDED=5
C_METHOD=6
C_INPROGRESS=8
C_CONFLICTED=11
C_PEERS=13
C_RISK=14
C_REASON=15
