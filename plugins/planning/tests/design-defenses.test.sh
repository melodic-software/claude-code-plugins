#!/usr/bin/env bash
# test-scope: plugins/planning/skills/design/SKILL.md
set -uo pipefail

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL="$PLUGIN_DIR/skills/design/SKILL.md"

# shellcheck source=../lib/test-ok-fail.sh
source "$PLUGIN_DIR/lib/test-ok-fail.sh"

pin() {
  local label="$1" phrase="$2"
  if grep -qF -- "$phrase" "$SKILL"; then
    ok "$label"
  else
    fail "$label — phrase not found in skills/design/SKILL.md: \"$phrase\""
  fi
}

[[ -f "$SKILL" ]] || {
  echo "FAIL: missing $SKILL" >&2
  exit 1
}

pin "a recorded quality requirement is a gate that survives compaction" \
  "- **A quality requirement the Brief records is settled.**"
pin "the gate forbids narrowing questions, not only re-asking the target" \
  "nor a question that narrows it"
pin "the gate sends a wording gap to a stated reading, not a question" \
  "design to the plainest reading and state it with its"
pin "every discussion round checks its questions against recorded quality requirements" \
  "Drop any question that re-opens or narrows a quality requirement the Brief records"

echo
echo "PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
