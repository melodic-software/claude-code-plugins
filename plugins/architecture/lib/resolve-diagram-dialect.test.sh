#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RESOLVE="$SCRIPT_DIR/resolve-diagram-dialect.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

doc() {
  # shellcheck disable=SC2016 # the fence is literal markdown
  printf '```yaml\ndiagram_dialect:\n%s```\n' "$1" >"$TMP/formats.md"
}

doc $'  data: dbml\n  system: likec4   # a comment\n'
assert_equals "system likec4" "$(bash "$RESOLVE" --kind system --formats "$TMP/formats.md")" "likec4"
assert_equals "data dbml" "$(bash "$RESOLVE" --kind data --formats "$TMP/formats.md")" "dbml"

doc $'  system: "c4-plantuml"\n'
assert_equals "system c4-plantuml, quoted" "$(bash "$RESOLVE" --kind system --formats "$TMP/formats.md")" "c4-plantuml"
assert_equals "data absent defaults to mermaid" "$(bash "$RESOLVE" --kind data --formats "$TMP/formats.md" 2>/dev/null)" "mermaid"

doc $'  system: mermaid\n'
got="$(bash "$RESOLVE" --kind system --formats "$TMP/formats.md" 2>"$TMP/err")"
assert_equals "system mermaid is refused" "$got" "none"
assert_contains "refusal names the value" "$(cat "$TMP/err")" "unrecognized value mermaid"

doc $'  data: mermaid\n'
got="$(bash "$RESOLVE" --kind system --formats "$TMP/formats.md" 2>"$TMP/err")"
assert_equals "system absent emits nothing" "$got" "none"
assert_contains "absent says no view" "$(cat "$TMP/err")" "unset (no C4 view emitted)"

got="$(bash "$RESOLVE" --kind system --formats "$TMP/missing.md" 2>/dev/null)"
assert_equals "system without a doc emits nothing" "$got" "none"
got="$(bash "$RESOLVE" --kind system 2>/dev/null)"
assert_equals "system without --formats emits nothing" "$got" "none"

bash "$RESOLVE" --kind other >/dev/null 2>&1
assert_equals "an unknown kind is a usage error" "$?" "2"

finish_cases
