#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUT="$ROOT/scripts/plugin-validate-exempt.mjs"
# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cat >"$TMP/ex.json" <<'JSON'
{"exemptions": [{"plugin": "p", "path": "bin", "message_prefix": "claude.ai refuses", "record": "docs/adr/x.md"}]}
JSON

report() {
  printf '{"success": false, "strict": true, "manifest": {"errors": %s, "warnings": []}, "contents": [{"errors": [], "warnings": %s}]}' "$1" "$2"
}
BIN='[{"path": "bin", "message": "claude.ai refuses a plugin with files in its bin/ folder", "code": null}]'
OTHER='[{"path": "description", "message": "No description", "code": null}]'

expect() {
  local label="$1" want="$2" plugin="$3" json="$4" rc=0
  printf '%s' "$json" | node "$SUT" "$plugin" "$TMP/ex.json" >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq "$want" ]]; then ok "$label"; else fail "$label: expected exit $want, got $rc"; fi
}

expect "only the recorded warning passes" 0 p "$(report '[]' "$BIN")"
expect "an extra warning fails" 1 p "$(report '[]' "${BIN%]}, ${OTHER#[}")"
expect "any error fails" 1 p "$(report '[{"path": "name", "message": "bad"}]' "$BIN")"
expect "a stale exemption fails" 1 p "$(report '[]' '[]')"
expect "another plugin gets no exemption" 1 q "$(report '[]' "$BIN")"
expect "a plugin with no exemption and no failures passes" 0 q "$(report '[]' '[]')"
expect "unreadable input is a usage error" 2 p "not json"

test_harness::report
