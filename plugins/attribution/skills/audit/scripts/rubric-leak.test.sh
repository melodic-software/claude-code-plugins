#!/usr/bin/env bash
# test-scope: plugins/attribution/skills/audit/reference/rubric.md
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
RUBRIC="$SCRIPT_DIR/../reference/rubric.md"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=plugins/attribution/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

check_rubric_file() {
  local file="$1"
  local hits=""
  hits="$(grep -niE '(^##[[:space:]]+version[[:space:]]+history|expected[[:space:]]+tally|golden[- ]set[[:space:]]+(score|tally|precision|count)[[:space:]]*[:=]|panel[[:space:]]+size[[:space:]]*[:=]?[[:space:]]*[0-9]+|golden[[:space:]]+case[[:space:]]+[A-Za-z0-9_-]+[[:space:]]+(turns|fails|passes)[[:space:]]+on)' "$file" || true)"
  if [[ -n "$hits" ]]; then
    printf '%s\n' "$hits" >&2
    return 1
  fi
  return 0
}

err=""
rc=0
err="$(check_rubric_file "$RUBRIC" 2>&1)" || rc=$?
assert_eq "live reference/rubric.md carries no leaked measurement results" "$rc" "0"
assert_eq "live reference/rubric.md emits no leak diagnostics" "$err" ""

seeded="$TMP/rubric-tally.md"
printf '# Rubric\nExpected tally: 14 stands, 6 clears.\n' >"$seeded"
rc=0
check_rubric_file "$seeded" 2>/dev/null || rc=$?
assert_eq "seeded expected tally fails rubric leak check" "$rc" "1"

seeded="$TMP/rubric-panel.md"
printf '# Rubric\nPanel size: 5 judges.\n' >"$seeded"
rc=0
check_rubric_file "$seeded" 2>/dev/null || rc=$?
assert_eq "seeded panel size fails rubric leak check" "$rc" "1"

seeded="$TMP/rubric-case.md"
printf '# Rubric\nGolden case G-04 turns on C3.\n' >"$seeded"
rc=0
check_rubric_file "$seeded" 2>/dev/null || rc=$?
assert_eq "seeded golden-case enumeration fails rubric leak check" "$rc" "1"

seeded="$TMP/rubric-history.md"
printf '# Rubric\n## Version history\n- v4: changed C3\n' >"$seeded"
rc=0
check_rubric_file "$seeded" 2>/dev/null || rc=$?
assert_eq "seeded version history heading fails rubric leak check" "$rc" "1"

printf 'PASS=%d FAIL=%d\n' "$((CASE_NUM - FAILED))" "$FAILED"
((FAILED == 0))
