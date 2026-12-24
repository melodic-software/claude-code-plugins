#!/usr/bin/env bash
# test-scope: plugins/guardrails/lib/powershell/ps-command.sh
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
# shellcheck source=../lib/powershell/ps-command.sh
source "$HOOK_DIR/../lib/powershell/ps-command.sh"

git_word_rc() {
  local rc=0
  ps::git_command_is_readonly "$1" || rc=$?
  printf '%s' "$rc"
}

for lead in ' ' $'\t' ';' '|' '&' '(' '{' '}' '"' "'" '/' "\\" ':' '='; do
  assert_eq "git after [$lead] is a command word" 0 "$(git_word_rc "x${lead}git.exe status")"
done
for lead in ')' ',' '.' '-' '_' '[' 'a'; do
  assert_eq "git after [$lead] is not a command word" 1 "$(git_word_rc "x${lead}git status")"
done

report
