#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SELF_DIR/.." || exit 2

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

script="scripts/check-detector-findings-crosswalk.sh"
tmp=""
fixture_tree::build tmp --label crosswalk

header='| Rule id | What fires it | The test the disposition is argued from | Tier or disposition | Auto-applicable |'
separator='|---|---|---|---|---|'
good_row='| a-plugin/a-skill/rule-thing | it fired | argued from the test because the limb matches | IMPORTANT | No |'

write_doc() {
  dest="$1"
  shift
  printf '%s\n' "# Doc" "" "$@" >"$dest"
}

expect() {
  label="$1"
  want="$2"
  doc="$3"
  want_msg="${4:-}"
  CROSSWALK_DOC="$doc" bash "$script" --check >"$tmp/out" 2>"$tmp/err"
  got=$?
  if [[ "$got" != "$want" ]]; then
    fail "$label — expected exit $want, got $got"
    cat "$tmp/err"
    return
  fi
  if [[ -n "$want_msg" ]] && ! grep -q -- "$want_msg" "$tmp/err"; then
    fail "$label — exit $got was right but the message was not; expected to see \"$want_msg\""
    cat "$tmp/err"
    return
  fi
  ok "$label"
}

table_case() {
  local label="$1" want="$2" want_msg="$3"
  shift 3
  write_doc "$tmp/table.md" "$header" "$separator" "$@"
  expect "$label" "$want" "$tmp/table.md" "$want_msg"
}

table_case "a conforming crosswalk passes" 0 "" "$good_row"

table_case "an empty test cell fails" 1 "EMPTY test cell" \
  '| a-plugin/a-skill/rule-thing | it fired |  | IMPORTANT | No |'

table_case "a test cell with no prose fails" 1 "no prose in it" \
  '| a-plugin/a-skill/rule-thing | it fired | — | IMPORTANT | No |'

table_case "an unqualified rule id fails" 1 "UNQUALIFIED" \
  '| rule-thing | it fired | argued from the test | IMPORTANT | No |'

table_case "an unescaped pipe fails rather than shifting cells" 1 "MALFORMED" \
  '| a-plugin/a-skill/rule-thing | fired on a|b | argued from the test | IMPORTANT | No |'

table_case "a correctly ESCAPED pipe passes" 0 "" \
  '| a-plugin/a-skill/rule-thing | fired on a\|b | argued from the test | IMPORTANT | No |'

table_case "an escaped pipe does not mask an empty test cell" 1 "EMPTY test cell" \
  '| a-plugin/a-skill/rule-thing | fired on a\|b |  | IMPORTANT | No |'

table_case "a test cell of only an escaped pipe has no prose and fails" 1 "no prose in it" \
  '| a-plugin/a-skill/rule-thing | it fired | \| | IMPORTANT | No |'

table_case "a duplicate rule id fails" 1 "already has a row" "$good_row" "$good_row"

table_case "an empty auto-applicable cell fails" 1 "leaves column 5 empty" \
  '| a-plugin/a-skill/rule-thing | it fired | argued from the test | IMPORTANT |  |'

write_doc "$tmp/no-header.md" "some prose but no crosswalk"
expect "a missing crosswalk table fails" 1 "$tmp/no-header.md" "has no crosswalk table header"

table_case "a crosswalk header with no rules fails" 1 "with no rule rows"

table_case "a restated findings-file table fails" 1 "RESTATED" "$good_row" "" \
  '| Rank | Tier | Confidence | Location | Surface(s) | Finding | Action |'

write_doc "$tmp/stray-table.md" \
  '| Outcome | Determined by | Home |' \
  '|---|---|---|' \
  '| something | someone | somewhere |' \
  "" "$header" "$separator" "$good_row"
expect "an unrelated neighboring table is ignored" 0 "$tmp/stray-table.md"

expect "an absent document fails" 1 "$tmp/does-not-exist.md" "does not exist"

test_harness::assert_unknown_mode "$script"

test_harness::report
