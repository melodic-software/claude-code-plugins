#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HUB="$SCRIPT_DIR/SKILL.md"

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*}/scripts/test-helpers.sh"

slice="$(head -c 20000 "$HUB")"
tail="$(tail -c +20001 "$HUB")"

assert_gate() {
  local phrase="$1"
  if [[ "$slice" == *"$phrase"* && "$tail" != *"$phrase"* ]]; then
    pass "inside the re-attach slice: $phrase"
  else
    fail "not confined to the re-attach slice" "$phrase" "absent from the first 20000 bytes, or repeated after them"
  fi
}

assert_gate 'Pass this session'"'"'s id on every direct helper invocation.'
# shellcheck disable=SC2016  # intentional literal phrase with backticks
assert_gate 'Never remove a worktree, and never run or emit its `git branch -D`, while its work is stranded'
assert_gate 'never nested inside any repository'"'"'s tree'

[[ $FAILED -eq 0 ]] || exit 1
