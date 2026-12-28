#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUT="$ROOT/scripts/plugin-validate-exempt.mjs"
EXEMPTIONS="$ROOT/scripts/fixtures/plugin-validate-exempt/exemptions.json"
LIVE_EXEMPTIONS="$ROOT/scripts/plugin-validate-exemptions.json"
CAPTURED="$ROOT/scripts/fixtures/plugin-validate-exempt/external-agents-strict.json"
# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

derive() {
  node "$ROOT/scripts/fixtures/plugin-validate-exempt/derive.mjs" "$CAPTURED" "$1"
}

expect() {
  local label="$1" want="$2" plugin="$3" json="$4" status="${5:-0}" rc=0
  printf '%s' "$json" | node "$SUT" "$plugin" "$EXEMPTIONS" "$status" >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq "$want" ]]; then ok "$label"; else fail "$label: expected exit $want, got $rc"; fi
}

expect "the captured report draws only the recorded warning" 0 external-agents "$(derive asIs)"
expect "an extra warning fails" 1 external-agents "$(derive extraWarning)"
expect "any error fails" 1 external-agents "$(derive error)"
expect "a stale exemption fails" 1 external-agents "$(derive noWarning)"
expect "another plugin gets no exemption" 1 other-plugin "$(derive asIs)"
expect "a plugin with no exemption and no failures passes" 0 other-plugin "$(derive noWarning)"
expect "an exempt warning excuses validate's own exit 1" 0 external-agents "$(derive asIs)" 1
expect "a failed report that lists nothing to exempt fails" 1 other-plugin "$(derive unexplainedFailure)"
expect "a failing validate exit under a clean report fails" 1 other-plugin "$(derive noWarning)" 1
expect "unreadable input is a usage error" 2 external-agents "not json"

rc=0
node -e 'const f=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));process.exit(Array.isArray(f.exemptions)?0:1)' "$LIVE_EXEMPTIONS" || rc=$?
if [[ "$rc" -eq 0 ]]; then ok "the live exemptions file is readable"; else fail "the live exemptions file is not a readable exemptions list"; fi

test_harness::report
