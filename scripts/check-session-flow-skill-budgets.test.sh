#!/usr/bin/env bash
# test-scope: plugins/session-flow/skills/*/SKILL.md
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "$SELF_DIR/.." && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2

check_budget() {
  local rel="$1" max_bytes="$2"
  local path="$ROOT/$rel"
  if [[ ! -f "$path" ]]; then
    bad "$rel exists" "missing $path"
    return
  fi
  local bytes
  bytes="$(wc -c <"$path" | tr -d '[:space:]')"
  if ((bytes <= max_bytes)); then
    ok "$rel (${bytes} B <= ${max_bytes} B)"
  else
    bad "$rel ceiling" "${bytes} B > ${max_bytes} B"
  fi
}

check_contains() {
  local rel="$1" needle="$2" label="$3"
  local path="$ROOT/$rel"
  if grep -Fq -- "$needle" "$path"; then
    ok "$rel keeps $label"
  else
    bad "$rel missing $label" "expected substring: $needle"
  fi
}

check_budget "plugins/session-flow/skills/continue-in-background/SKILL.md" 16800
check_budget "plugins/session-flow/skills/audit-sessions/SKILL.md" 14200
check_budget "plugins/session-flow/skills/orchestrate/SKILL.md" 14200
check_budget "plugins/session-flow/skills/keep-going/SKILL.md" 11500

check_contains "plugins/session-flow/skills/continue-in-background/SKILL.md" 'git status --porcelain -uall' "dirty-tree -uall gate"
check_contains "plugins/session-flow/skills/continue-in-background/SKILL.md" 'CLAUDE_CODE_FORCE_SESSION_PERSISTENCE=1' "persistence override"
check_contains "plugins/session-flow/skills/continue-in-background/SKILL.md" 'Withheld suggestion (unattended): /background' "unattended /background marker"
check_contains "plugins/session-flow/skills/continue-in-background/SKILL.md" 'not even a note that it was skipped or why.' "silent native_suggestions off rule"

check_contains "plugins/session-flow/skills/audit-sessions/SKILL.md" 'audit-sessions.sweep/v1' "sweep-only schema version"
check_contains "plugins/session-flow/skills/audit-sessions/SKILL.md" 'Withheld suggestion (unattended): /insights' "unattended /insights marker"
check_contains "plugins/session-flow/skills/audit-sessions/SKILL.md" 'not even a note that it was skipped or why.' "silent native_suggestions off rule"
check_contains "plugins/session-flow/skills/audit-sessions/SKILL.md" 'correction-verdicts.json' "correction verdict file"

check_contains "plugins/session-flow/skills/orchestrate/SKILL.md" 'You are a spawned worker and did not inherit' "worker opening line"
check_contains "plugins/session-flow/skills/orchestrate/SKILL.md" 'never end your turn to wait on your own background job.' "worker waiting line"
check_contains "plugins/session-flow/skills/orchestrate/SKILL.md" 'verification: skipped (<level>)' "verification skip marker"
check_contains "plugins/session-flow/skills/orchestrate/SKILL.md" 'parse-concern-value.sh" --strict' "worker_continuation parser"
check_contains "plugins/session-flow/skills/orchestrate/SKILL.md" 'read-verification.sh" --plugin session-flow --skill orchestrate' "verification level reader"
check_contains "plugins/session-flow/skills/orchestrate/SKILL.md" 'worker_continuation: respawn (' "worker_continuation report line"
check_contains "plugins/session-flow/skills/orchestrate/SKILL.md" '(U+2500)' "dashed rail character"

check_contains "plugins/session-flow/skills/keep-going/SKILL.md" 'Original goal' "Original goal defect gate"
check_contains "plugins/session-flow/skills/keep-going/SKILL.md" 'check-child-input-wait.py' "child input wait script"
check_contains "plugins/session-flow/skills/keep-going/SKILL.md" 'compare-account.py' "account compare script"

test_harness::report
