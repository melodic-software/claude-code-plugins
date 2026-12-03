#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scenarios.sh
source "$SCRIPT_DIR/scenarios.sh"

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

check "joins rules with commas" \
  "$(allowed_tools_value Read 'Bash(git:*)' 'Bash(bash scripts/*)')" \
  'Read,Bash(git:*),Bash(bash scripts/*)'
check "keeps a quoted helper path whole" \
  "$(allowed_tools_value 'Bash(bash "/tmp/run 1/pointer-line.sh":*)')" \
  'Bash(bash "/tmp/run 1/pointer-line.sh":*)'

allowed_tools_value 'Bash(bash /tmp/a,b/pointer-line.sh:*)' >/dev/null
check "refuses a rule holding a comma" "$?" 1
allowed_tools_value >/dev/null
check "refuses no rules" "$?" 1

printf '%d cases, %d failed\n' "$CASES" "$FAILED"
((FAILED == 0))
