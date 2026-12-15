#!/usr/bin/env bash
# test-scope: plugins/developer-experience/evals/fixtures/states/* plugins/developer-experience/evals/fixtures/tarnquill/* plugins/developer-experience/evals/fixtures/brackenfold/*
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRATCH="$(mktemp -d)" || exit 1
trap 'rm -rf "$SCRATCH"' EXIT

FAILED=0
CASES=0

check() {
  CASES=$((CASES + 1))
  if [[ "$2" == "$3" ]]; then
    printf 'PASS: %s\n' "$1"
  else
    FAILED=$((FAILED + 1))
    printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$3" "$2"
  fi
}

# Prints every file the committed AGENTS.md says to read before changing developer tools, or none.
named_file() {
  local agents named
  agents="$(git -C "$1" show HEAD:AGENTS.md)" || {
    printf 'no committed AGENTS.md\n'
    return
  }
  # shellcheck disable=SC2016 # the backticks are markdown code spans
  named="$(sed -n 's/.*developer tools.*read `\([^`]*\)`.*/\1/p' <<<"$agents")"
  printf '%s\n' "${named:-none}"
}

check_state() {
  local name="$1" state="$2" expected="$3" dest="$SCRATCH/$1-$2"
  bash "$SCRIPT_DIR/seed.sh" "$name" "$state" "$dest"
  check "$name $state seeds" "$?" 0
  check "$name $state: AGENTS.md names $expected" "$(named_file "$dest")" "$expected"
  if [[ "$expected" != none ]]; then
    git -C "$dest" cat-file -e "HEAD:$expected" 2>/dev/null
    check "$name $state commits $expected" "$?" 0
  fi
}

for name in tarnquill brackenfold; do
  check_state "$name" bare none
  check_state "$name" conventions-only none
  check_state "$name" converged docs/conventions/developer-experience.md
done
check_state tarnquill legacy .claude/developer-experience.md

printf '%d cases, %d failed\n' "$CASES" "$FAILED"
((FAILED == 0))
