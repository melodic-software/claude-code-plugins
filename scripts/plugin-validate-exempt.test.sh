#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUT="$ROOT/scripts/plugin-validate-exempt.mjs"
EXEMPTIONS="$ROOT/scripts/plugin-validate-exemptions.json"
# Captured from `claude plugin validate --json --strict plugins/external-agents` (paths rooted at /repo).
CAPTURED="$ROOT/scripts/fixtures/plugin-validate-exempt/external-agents-strict.json"
# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

derive() {
  node "$ROOT/scripts/fixtures/plugin-validate-exempt/derive.mjs" "$CAPTURED" "$1"
}

expect() {
  local label="$1" want="$2" plugin="$3" json="$4" rc=0
  printf '%s' "$json" | node "$SUT" "$plugin" "$EXEMPTIONS" >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq "$want" ]]; then ok "$label"; else fail "$label: expected exit $want, got $rc"; fi
}

expect "the captured report draws only the recorded warning" 0 external-agents "$(derive asIs)"
expect "an extra warning fails" 1 external-agents "$(derive extraWarning)"
expect "any error fails" 1 external-agents "$(derive error)"
expect "a stale exemption fails" 1 external-agents "$(derive noWarning)"
expect "another plugin gets no exemption" 1 other-plugin "$(derive asIs)"
expect "a plugin with no exemption and no failures passes" 0 other-plugin "$(derive noWarning)"
expect "unreadable input is a usage error" 2 external-agents "not json"

test_harness::report
