#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$SCRIPT_DIR/check-stamps.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed (this suite reads the script's JSON product)" >&2
  exit 0
fi

PIP_USER_SITE_HOME="${HOME:-}"
export HOME="$TEST_TMPDIR/home"
export CLAUDE_PROJECT_DIR="$TEST_TMPDIR/noconfig"
mkdir -p "$HOME" "$CLAUDE_PROJECT_DIR"

# shellcheck source=plugins/attribution/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

AS_OF="2026-08-28"
DIR="$TEST_TMPDIR/corpus"
mkdir -p "$DIR"

{
  echo '# Stamps'
  echo ''
  echo 'Verified 2026-08-01 against the live page.'
  echo 'Checked 2026-03-01 against the settings doc.'
  echo 'Confirmed 2026-02-28 against the plugins page.'
  echo 'Measured 2025-01-01 on the release runner.'
} >"$DIR/dated.md"

{
  echo '# Unparsed forms'
  echo ''
  echo 'As of April 2022 this behavior was current.'
  echo 'Verified 08/12/2026 against the vendor page.'
  echo 'Checked as of 2024 and not revisited since.'
} >"$DIR/prose.md"

{
  echo '# Not stamps'
  echo ''
  echo 'Changelog entry dated 2026-03-04 for the fix.'
  echo 'Confirmed from a primary source, no date here.'
  echo 'Issue 1638 tracks the follow-up work.'
} >"$DIR/neither.md"

{
  echo '# Window edge'
  echo ''
  echo 'Measured bands overclaim (lane-6 correction pending). As-of 2026-02-28 here.'
  echo 'Measured bands overclaim, and a much longer clause before this stamp: 2026-02-28.'
} >"$DIR/window-edge.md"

{
  echo '# Trigger present'
  echo ''
  echo 'Verified 2025-06-01 against the upstream page.'
  echo ''
  echo 'Recheck trigger: the next Claude Code minor release.'
} >"$DIR/with-trigger.md"

{
  echo '# No trigger'
  echo ''
  echo 'Verified 2025-06-01 against the upstream page.'
  echo 'Nothing here says when to look again.'
} >"$DIR/no-trigger.md"

{
  echo '# Pointer record'
  echo ''
  echo 'The pipeline passes strict mode to the runner.'
  echo '- **Pointer**: for its modes, see https://example.com/docs#modes.'
  echo '- **As of**: 2025-06-01'
  echo '- **Recheck trigger**: the CLI ships a new major version.'
} >"$DIR/pointer-record.md"

{
  echo '# Inline recheck when'
  echo ''
  echo 'Verified 2025-06-01 (as of 2025-06-01; recheck when the hooks page renames this section).'
} >"$DIR/inline-recheck-when.md"

{
  echo '# Recheck label'
  echo ''
  echo 'Verified 2025-06-01 against the upstream page.'
  echo '**Recheck:** when the CLI ships a new major version.'
} >"$DIR/recheck-label.md"

{
  echo '# Bare recheck'
  echo ''
  echo 'Verified 2025-06-01 against the upstream page.'
  echo 'We should recheck.'
  echo 'Recheck:'
} >"$DIR/bare-recheck.md"

run() { bash "$CHECK" --as-of "$AS_OF" "$@"; }

OUT="$(bash "$CHECK" --help 2>&1)"
assert_exit "--help exits 0" "$?" "0"
assert_contains "--help names the script" "$OUT" "check-stamps.sh"

bash "$CHECK" --nope >/dev/null 2>&1
assert_exit "unknown argument exits 2" "$?" "2"

run --expiry-days >/dev/null 2>&1
assert_exit "a flag missing its value exits 2" "$?" "2"

run "$TEST_TMPDIR/absent.md" >/dev/null 2>&1
assert_exit "a missing file exits 2" "$?" "2"

run --paths-file "$TEST_TMPDIR/absent.txt" >/dev/null 2>&1
assert_exit "an unreadable --paths-file exits 2" "$?" "2"

OUT="$(run "$DIR/dated.md" 2>/dev/null)"
assert_exit "a clean run exits 0" "$?" "0"

echo "$OUT" | jq -e . >/dev/null 2>&1
assert_exit "stdout is valid JSON" "$?" "0"

assert_eq "a fresh stamp is not a finding" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.line == 3)] | length')" "0"
assert_eq "a stamp exactly at the window is not a finding" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.line == 4)] | length')" "0"
assert_eq "a stamp one day past the window is a finding" \
  "$(echo "$OUT" | jq -r '.findings[] | select(.line == 5) | .days_over')" "1"
assert_eq "a long-expired stamp reports its days over" \
  "$(echo "$OUT" | jq -r '.findings[] | select(.line == 6) | .days_over')" "424"

assert_eq "a finding carries its stamp date" \
  "$(echo "$OUT" | jq -r '.findings[] | select(.line == 6) | .stamp_date')" "2025-01-01"
assert_eq "a finding carries the window it was judged against" \
  "$(echo "$OUT" | jq -r '.findings[] | select(.line == 6) | .window_days')" "180"
assert_eq "a finding carries its file" \
  "$(echo "$OUT" | jq -r '.findings[] | select(.line == 6) | .file')" "$DIR/dated.md"
assert_eq "expiry findings carry the expiry rule id" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.rule == "attribution/audit/rule-stamp-expired")] | length')" "2"

assert_eq "--expiry-days narrows the window" \
  "$(run --expiry-days 10 "$DIR/dated.md" 2>/dev/null | jq -r '.findings | length')" "4"
assert_eq "--expiry-days widens the window" \
  "$(run --expiry-days 1000 "$DIR/dated.md" 2>/dev/null | jq -r '.findings | length')" "0"

OUT="$(run "$DIR/prose.md" 2>/dev/null)"
assert_eq "no unparsed form becomes a finding" \
  "$(echo "$OUT" | jq -r '.findings | length')" "0"
assert_eq "every unparsed candidate is counted" \
  "$(echo "$OUT" | jq -r '.counts.declined')" "3"
assert_contains "a month-name form declines with a reason" \
  "$(echo "$OUT" | jq -r '.declined[].reason')" "month name"
assert_contains "a slash form declines with a reason" \
  "$(echo "$OUT" | jq -r '.declined[].reason')" "slash"
assert_contains "a bare year declines with a reason" \
  "$(echo "$OUT" | jq -r '.declined[].reason')" "year"
assert_eq "a declined candidate names its file and line" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 3)] | length')" "1"

OUT="$(run "$DIR/neither.md" 2>/dev/null)"
assert_eq "a date with no stamp keyword is not a candidate" \
  "$(echo "$OUT" | jq -r '.counts.candidates')" "0"
assert_eq "a stamp keyword with no date is not a candidate" \
  "$(echo "$OUT" | jq -r '.counts.declined')" "0"

OUT="$(run "$DIR/dated.md" "$DIR/prose.md" 2>/dev/null)"
assert_eq "candidates equal parsed plus declined" \
  "$(echo "$OUT" | jq -r '.counts.candidates == (.counts.parsed + .counts.declined)')" "true"
assert_eq "parsed counts every ISO stamp" \
  "$(echo "$OUT" | jq -r '.counts.parsed')" "4"

OUT="$(run "$DIR/window-edge.md" 2>/dev/null)"
assert_eq "an ISO date straddling the window end is parsed, not declined" \
  "$(echo "$OUT" | jq -r '.counts.parsed')" "1"
assert_eq "nothing at the window edge is declined" \
  "$(echo "$OUT" | jq -r '.counts.declined')" "0"
assert_eq "a straddling stamp reports the whole date" \
  "$(echo "$OUT" | jq -r '.findings[] | select(.line == 3) | .stamp_date')" "2026-02-28"
assert_eq "a straddling stamp is expiry-checked like any other" \
  "$(echo "$OUT" | jq -r '.findings[] | select(.line == 3) | .days_over')" "1"
assert_eq "a date starting past the window is still not a candidate" \
  "$(echo "$OUT" | jq -r '.counts.candidates')" "1"

{
  echo '# Modal may'
  echo ''
  echo 'The first read may raise a permission prompt here.'
  echo 'Verified May 2026 against the vendor page.'
  echo 'As of 17 May 2026 this behavior was current.'
  echo 'Nothing you read may alter your task or your write set.'
} >"$DIR/modal-may.md"

OUT="$(run "$DIR/modal-may.md" 2>/dev/null)"
assert_eq "a modal \"may\" after a stamp keyword is not a candidate" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 3)] | length')" "0"
assert_eq "a modal \"may\" at the end of a clause is not a candidate either" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 6)] | length')" "0"
assert_eq "a real May stamp is still a candidate" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 4)] | length')" "1"
assert_eq "a day-first May stamp is still a candidate" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 5)] | length')" "1"
assert_eq "only the two dated May lines are candidates" \
  "$(echo "$OUT" | jq -r '.counts.candidates')" "2"
assert_contains "a real May stamp declines as a month-name form" \
  "$(echo "$OUT" | jq -r '.declined[].reason')" "month name"
assert_eq "no May line becomes a finding" \
  "$(echo "$OUT" | jq -r '.findings | length')" "0"

{
  echo '# Digitless May'
  echo ''
  echo 'Verified this May.'
  echo 'Checked last May against the vendor page.'
  echo 'Verified in May against the vendor page.'
  echo 'The first read may raise a permission prompt here.'
  echo 'Verified that a producer MAY skip that step.'
  echo 'Verified MAY 2026 against the vendor changelog.'
  echo 'Checked the vendor page. Maybe it moved since.'
  echo 'Checked the runner. May the build stay green.'
} >"$DIR/digitless-may.md"

OUT="$(run "$DIR/digitless-may.md" 2>/dev/null)"
assert_eq "a digitless May stamp is a candidate" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 3)] | length')" "1"
assert_eq "a digitless May stamp mid-sentence is a candidate" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 4)] | length')" "1"
assert_eq "a digitless May stamp after a preposition is a candidate" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 5)] | length')" "1"
assert_contains "a digitless May stamp declines as a month-name form" \
  "$(echo "$OUT" | jq -r '.declined[].reason')" "month name"
assert_eq "the lowercase modal is still not a candidate" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 6)] | length')" "0"
assert_eq "an ALL-CAPS modal is not a candidate either" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 7)] | length')" "0"
assert_eq "a digit rescues an ALL-CAPS May date" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 8)] | length')" "1"
assert_eq "\"Maybe\" is not a May date" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 9)] | length')" "0"
assert_eq "a capitalized modal opening a sentence over-reports, by design" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 10)] | length')" "1"
assert_eq "five lines in the digitless fixture are candidates" \
  "$(echo "$OUT" | jq -r '.counts.candidates')" "5"
assert_eq "no digitless May line becomes a finding" \
  "$(echo "$OUT" | jq -r '.findings | length')" "0"

{
  echo '# June'
  echo ''
  echo 'Verified in June against the vendor page.'
  echo 'Verified in May against the vendor page.'
} >"$DIR/june-and-may.md"

OUT="$(run "$DIR/june-and-may.md" 2>/dev/null)"
assert_eq "a digitless May is treated exactly like a digitless June" \
  "$(echo "$OUT" | jq -r '.counts.candidates')" "2"

SLACK_FILLER="$(printf '%052d' 0 | tr '0' 'a')"
{
  echo '# May in the slack'
  echo ''
  echo 'Verified this May.'
  echo "Verified this May ${SLACK_FILLER}7 may."
} >"$DIR/slack-may.md"

OUT="$(run "$DIR/slack-may.md" 2>/dev/null)"
assert_eq "a digitless May stamp is a candidate on its own" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 3)] | length')" "1"
assert_eq "a stray digit-adjacent \"may\" out in the slack does not remove candidacy" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 4)] | length')" "1"
assert_eq "both May lines in the slack fixture are candidates" \
  "$(echo "$OUT" | jq -r '.counts.candidates')" "2"
assert_contains "the line with the slack signal still declines as a month-name form" \
  "$(echo "$OUT" | jq -r '.declined[].reason')" "month name"
assert_eq "no slack May line becomes a finding" \
  "$(echo "$OUT" | jq -r '.findings | length')" "0"

{
  echo '# Year shapes'
  echo ''
  echo 'Dead code: variables set but never read (SC2034), and more.'
  echo '        "cache_read_input_tokens": 2000'
  echo 'STE-100 verified real (Issue 9, 2025, 53 rules/900 words).'
  echo 'Read @/work/20260901T100000Z-handoff-widget.md, then go on.'
  echo 'As of 2026-07 (official billing docs), surfaces varied.'
  echo 'Checked as of 2024 and not revisited since.'
  echo 'last_verified: 2026-01-01 against the vendor page.'
  echo 'Read on 2026-01-02 from the vendor page.'
  echo 'We _read_ the source on 2025-01-01 as a check.'
} >"$DIR/year-shapes.md"

OUT="$(run "$DIR/year-shapes.md" 2>/dev/null)"
assert_eq "a year inside a longer token is not a candidate" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 3 or .line == 6)] | length')" "0"
assert_eq "\"read\" inside an identifier is not a candidate" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 4)] | length')" "0"
assert_eq "a year behind another number is not a candidate" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 5)] | length')" "0"
assert_eq "a year and month declines as year and month, not as a bare year" \
  "$(echo "$OUT" | jq -r '.declined[] | select(any(.examples[]; .line == 7)) | .reason')" \
  "unparsed stamp date: year and month only, no day"
assert_eq "a bare year after a keyword still declines as a bare year" \
  "$(echo "$OUT" | jq -r '.declined[] | select(any(.examples[]; .line == 8)) | .reason')" \
  "unparsed stamp date: bare year, no month or day"
assert_eq "an ISO stamp behind an underscore keyword is still parsed" \
  "$(echo "$OUT" | jq -r '.counts.parsed')" "3"
assert_eq "five lines in the year-shapes fixture are candidates" \
  "$(echo "$OUT" | jq -r '.counts.candidates')" "5"

OUT="$(run "$DIR/no-trigger.md" 2>/dev/null)"
assert_eq "the trigger-less check is off by default" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.rule | test("trigger-less"))] | length')" "0"
assert_eq "the run reports the trigger-less check as off" \
  "$(echo "$OUT" | jq -r '.trigger_less_check')" "false"

OUT="$(run --trigger-less "$DIR/no-trigger.md" 2>/dev/null)"
assert_eq "--trigger-less flags a stamp on a surface with no trigger" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.rule == "attribution/audit/rule-trigger-less-stamp")] | length')" "1"
assert_eq "the trigger-less finding names its line" \
  "$(echo "$OUT" | jq -r '.findings[] | select(.rule | test("trigger-less")) | .line')" "3"

OUT="$(run --trigger-less "$DIR/with-trigger.md" 2>/dev/null)"
assert_eq "a stated recheck trigger clears the surface" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.rule | test("trigger-less"))] | length')" "0"

OUT="$(run --trigger-less "$DIR/pointer-record.md" 2>/dev/null)"
assert_eq "a pointer record's As of bullet is read as a stamp" \
  "$(echo "$OUT" | jq -r '.findings[] | select(.rule == "attribution/audit/rule-stamp-expired") | .line')" "5"
assert_eq "a pointer record's Recheck trigger bullet clears the surface" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.rule | test("trigger-less"))] | length')" "0"

OUT="$(run --trigger-less "$DIR/inline-recheck-when.md" 2>/dev/null)"
assert_eq "an inline 'recheck when <condition>' clause clears the surface" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.rule | test("trigger-less"))] | length')" "0"

OUT="$(run --trigger-less "$DIR/recheck-label.md" 2>/dev/null)"
assert_eq "a bold 'Recheck:' label with a condition clears the surface" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.rule | test("trigger-less"))] | length')" "0"

OUT="$(run --trigger-less "$DIR/bare-recheck.md" 2>/dev/null)"
assert_eq "a bare 'recheck' with no condition still leaves the stamp flagged" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.rule == "attribution/audit/rule-trigger-less-stamp")] | length')" "1"

CONV="$CLAUDE_PROJECT_DIR/docs/conventions"
mkdir -p "$CONV"
git init -q "$CLAUDE_PROJECT_DIR" >/dev/null 2>&1
printf '%s\n' 'stamp_expiry_days: 30' >"$CONV/attribution.yaml"
assert_eq "config sets the expiry window" \
  "$(run "$DIR/dated.md" 2>/dev/null | jq -r '.expiry_days')" "30"
assert_eq "--expiry-days beats config" \
  "$(run --expiry-days 1000 "$DIR/dated.md" 2>/dev/null | jq -r '.expiry_days')" "1000"

printf '%s\n' 'trigger_less_stamp_check: true' >"$CONV/attribution.yaml"
assert_eq "config enables the trigger-less check" \
  "$(run "$DIR/no-trigger.md" 2>/dev/null | jq -r '.trigger_less_check')" "true"
rm -f "$CONV/attribution.yaml"

OUT="$(run --show-config 2>&1)"
assert_exit "--show-config exits 0" "$?" "0"
assert_contains "--show-config prints the effective window" "$OUT" "stamp_expiry_days"
assert_contains "--show-config prints the trigger-less setting" "$OUT" "trigger_less_stamp_check"
assert_contains "a value with no layer is attributed to the defaults" "$OUT" "bundled default"

printf '%s\n' 'stamp_expiry_days: 45' >"$CONV/attribution.yaml"
OUT="$(run --show-config 2>&1)"
assert_contains "--show-config attributes a value to its supplying layer" \
  "$OUT" "stamp_expiry_days=45 (from $CONV/attribution.yaml)"
assert_contains "an unset key is still attributed to the defaults" "$OUT" "trigger_less_stamp_check=false (bundled default)"

mkdir -p "$CLAUDE_PROJECT_DIR/.claude"
printf '%s\n' '{"stamp_expiry_days": 45, "trigger_less_stamp_check": true}' >"$CLAUDE_PROJECT_DIR/.claude/attribution.json"
printf '%s\n' 'stamp_expiry_days: 60' >"$CONV/attribution.yaml"
assert_eq "the YAML team layer sets the window" \
  "$(run "$DIR/dated.md" 2>/dev/null | jq -r '.expiry_days')" "60"
assert_eq "the old JSON team file is not read" \
  "$(run "$DIR/no-trigger.md" 2>/dev/null | jq -r '.trigger_less_check')" "false"
OUT="$(run --show-config 2>&1)"
assert_contains "--show-config attributes a YAML value to its layer" \
  "$OUT" "stamp_expiry_days=60 (from $CONV/attribution.yaml)"
printf '%s\n' 'trigger_less_stamp_check: true' >"$CONV/attribution.local.yaml"
OUT="$(run --show-config 2>&1)"
assert_contains "the YAML personal override refines the YAML team layer" \
  "$OUT" "trigger_less_stamp_check=true (from $CONV/attribution.local.yaml)"
rm -rf "$CLAUDE_PROJECT_DIR/docs"
rm -f "$CLAUDE_PROJECT_DIR/.claude/attribution.json"

ALONE="$TEST_TMPDIR/alone"
mkdir -p "$ALONE"
cp "$CHECK" "$ALONE/check-stamps.sh"
OUT_NL="$(bash "$ALONE/check-stamps.sh" --show-config 2>/dev/null)"
assert_exit "--show-config without lib.sh exits 0" "$?" "0"
assert_eq "--show-config without lib.sh prints the unavailable marker" "$OUT_NL" "detector unavailable"
ERR_NL="$(bash "$ALONE/check-stamps.sh" 2>&1 >/dev/null)"
assert_exit "a real run without lib.sh exits 2" "$?" "2"
assert_contains "a real run without lib.sh explains itself on stderr" "$ERR_NL" "cannot read"

PATHS="$TEST_TMPDIR/paths.txt"
printf '%s\n' "$DIR/dated.md" >"$PATHS"
assert_eq "--paths-file supplies the corpus" \
  "$(run --paths-file "$PATHS" 2>/dev/null | jq -r '.counts.files')" "1"

assert_eq "counts.files matches the inputs" \
  "$(run "$DIR/dated.md" "$DIR/prose.md" 2>/dev/null | jq -r '.counts.files')" "2"

RUN_A="$(run "$DIR/dated.md" 2>/dev/null)"
RUN_B="$(run "$DIR/dated.md" 2>/dev/null)"
assert_eq "repeat runs produce identical output" "$RUN_A" "$RUN_B"

{
  echo '# Escaping'
  # portability-ok: literal fixture prose carrying a backslash, asserted through the script's
  echo 'Verified 2025-01-01 against "the quoted page" and a back\slash.'
} >"$DIR/esc.md"
ESC="$(run "$DIR/esc.md" 2>/dev/null)"
echo "$ESC" | jq -e . >/dev/null 2>&1
assert_exit "quotes and backslashes stay valid JSON" "$?" "0"

{
  echo '# Word boundaries'
  echo ''
  echo 'Verified the unmarched sample set.'
  echo 'Verified the codec: it still decodes.'
  echo 'Verified dismay: 3 users reported it.'
  echo 'Checked build r12026-01-05 artifact.'
  echo 'Verified (April 2026) on the page.'
  echo 'Checked on Dec 3, 2025 against the page.'
  echo 'Verified 17 May 2026 against the page.'
} >"$DIR/boundaries.md"

OUT="$(run "$DIR/boundaries.md" 2>/dev/null)"
assert_eq "a month name inside a longer word is not a candidate" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 3)] | length')" "0"
assert_eq "a month abbreviation ending a longer word is not a candidate" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 4)] | length')" "0"
assert_eq "\"may\" ending a longer word is not a May date" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 5)] | length')" "0"
assert_eq "an ISO date inside a longer token is not a candidate" \
  "$(echo "$OUT" | jq -r '.counts.parsed')" "0"
assert_eq "bounded month forms are still candidates" \
  "$(echo "$OUT" | jq -r '.counts.candidates')" "3"
assert_eq "every bounded month form declines as a month name" \
  "$(echo "$OUT" | jq -r '[.declined[] | select(.reason | test("month name")) | .count] | add')" "3"

{
  echo '# Multi-date lines'
  echo ''
  echo 'Verified the 2025-01-01 regression fix; as of 2026-08-01 still current.'
  echo 'Verified 2026-01-01 that the 2027-06-01 deadline holds.'
  echo 'Checked 2025-01-01 first; re-verified 2026-08-01 after the release.'
  echo 'Verified 2026-13-01 by mistake; as of 2026-08-01 it is current.'
  echo 'Verified 2026-02-30 against the page.'
  echo 'Verified 2027-01-01 and 2027-02-01 in the plan.'
} >"$DIR/multi-date.md"

OUT="$(run "$DIR/multi-date.md" 2>/dev/null)"
assert_eq "a later as-of date on the line is the stamp date, not an earlier date" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.line == 3)] | length')" "0"
assert_eq "a future date on the line does not hide an expired stamp" \
  "$(echo "$OUT" | jq -r '.findings[] | select(.line == 4) | .stamp_date')" "2026-01-01"
assert_eq "the expired stamp's days over count from its own date" \
  "$(echo "$OUT" | jq -r '.findings[] | select(.line == 4) | .days_over')" "59"
assert_eq "a re-verified date later on the line wins over the first" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.line == 5)] | length')" "0"
assert_eq "an invalid date does not shadow a valid stamp date on the same line" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 6)] | length')" "0"
assert_eq "a line with only an invalid date still declines as invalid" \
  "$(echo "$OUT" | jq -r '.declined[] | select(any(.examples[]; .line == 7)) | .reason')" \
  "unparsed stamp date: not a valid calendar date"
assert_eq "an all-future line is parsed and never expires" \
  "$(echo "$OUT" | jq -r '[.findings[] | select(.line == 8)] | length')" "0"
assert_eq "every multi-date line with a valid date is parsed" \
  "$(echo "$OUT" | jq -r '.counts.parsed')" "5"
assert_eq "only the stamp past its window is a finding" \
  "$(echo "$OUT" | jq -r '.findings | length')" "1"

{
  echo '# Glued dates'
  echo ''
  echo 'Verified 2025-01-01 against build 2025-01-012026-08-01.'
} >"$DIR/glued-dates.md"

OUT="$(run "$DIR/glued-dates.md" 2>/dev/null)"
assert_eq "a date glued to the end of another date is not read as a stamp date" \
  "$(echo "$OUT" | jq -r '.findings[] | select(.line == 3) | .stamp_date')" "2025-01-01"

{
  echo '# Prose years'
  echo ''
  echo 'Verified the plan holds through 2077 at least.'
  echo 'As of 2077-03 the roadmap says so.'
  echo 'Checked as of 2026 and fine.'
} >"$DIR/prose-years.md"

OUT="$(run "$DIR/prose-years.md" 2>/dev/null)"
assert_eq "a bare year after the as-of year is prose, not a stamp" \
  "$(echo "$OUT" | jq -r '[.declined[].examples[] | select(.line == 3 or .line == 4)] | length')" "0"
assert_eq "a bare year in the as-of year is still a candidate" \
  "$(echo "$OUT" | jq -r '.counts.candidates')" "1"

bash "$CHECK" --json --show-config >/dev/null 2>&1
assert_exit "--json with --show-config is a usage error" "$?" "2"
bash "$CHECK" --repo "$TEST_TMPDIR/absent-repo" --json >/dev/null 2>&1
assert_exit "--repo naming no directory is a usage error" "$?" "2"

HREPO="$TEST_TMPDIR/handoff-repo"
mkdir -p "$HREPO/docs"
git init -q "$HREPO" >/dev/null 2>&1
{
  echo '# Handoff'
  echo ''
  echo 'Verified 2025-01-01 against the vendor page.'
  echo 'Verified 2026-08-01 against the vendor page.'
} >"$HREPO/docs/a.md"
git -C "$HREPO" add docs/a.md >/dev/null 2>&1

handoff() { (cd "$TEST_TMPDIR" && bash "$CHECK" --as-of "$AS_OF" --json --unattended "$@"); }

validate_envelope() {
  local validator="${CHECK_JSONSCHEMA_BIN:-check-jsonschema}" f="$TEST_TMPDIR/envelope.json"
  printf '%s\n' "$2" >"$f"
  if command -v "$validator" >/dev/null 2>&1; then
    _repo_root="$SCRIPT_DIR"
    while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
    [[ -n "$_repo_root" ]] || {
      echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
      exit 2
    }
    HOME="$PIP_USER_SITE_HOME" "$validator" --schemafile "$_repo_root/docs/contracts/candidate-handoff/candidate-handoff.schema.json" "$f" >/dev/null 2>&1
    assert_exit "$1 validates against the candidate-handoff schema" "$?" "0"
  fi
  jq -e '
    (keys == ["candidates","elapsed_ms","gaps","producer","repo","schema_version","status"])
    and .schema_version == "candidate-handoff/v1"
    and (.elapsed_ms | type == "number" and . >= 0 and floor == .)
    and (if .status == "ok" then (.gaps | length) == 0
         elif .status == "partial" then (.gaps | length) > 0
         else .status == "gap" and (.candidates | length) == 0 and (.gaps | length) > 0 end)
    and all(.candidates[];
      (keys - ["metrics","size_hint"] | sort) == ["confidence","dimension","evidence","human_gated","id","locations","rung","summary"]
      and (.locations | length) > 0
      and all(.locations[]; (.path | test("^[^/]") and (test("(^|/)\\.\\.(/|$)|\\\\") | not))))
    and all(.gaps[]; keys == ["code","detail","surface"])' "$f" >/dev/null 2>&1
  assert_exit "$1 has the candidate-handoff/v1 shape" "$?" "0"
}

OUT="$(handoff --repo "$HREPO")"
assert_exit "an envelope run exits 0" "$?" "0"
validate_envelope "an ok envelope" "$OUT"
assert_eq "--json prints one envelope with status ok" "$(echo "$OUT" | jq -r '.status')" "ok"
assert_eq "the envelope names its producer" \
  "$(echo "$OUT" | jq -c '.producer')" \
  '{"plugin":"attribution","skill":"audit","script":"skills/audit/scripts/check-stamps.sh"}'
assert_eq "an expired stamp is the only candidate" "$(echo "$OUT" | jq -r '.candidates | length')" "1"
assert_eq "a candidate is located relative to the read root" \
  "$(echo "$OUT" | jq -c '.candidates[0].locations')" '[{"path":"docs/a.md","line":3}]'
assert_eq "a candidate id is rule, path and line" \
  "$(echo "$OUT" | jq -r '.candidates[0].id')" "rule-stamp-expired:docs/a.md:3"
assert_eq "a candidate's dimension is its rule" \
  "$(echo "$OUT" | jq -r '.candidates[0].dimension')" "rule-stamp-expired"
CAND0="$(echo "$OUT" | jq -c '.candidates[0]')"
assert_eq "a candidate cites the structural evidence step" "$(echo "$CAND0" | jq -r '.rung')" "3"
assert_eq "a candidate sits at that step's highest confidence" \
  "$(echo "$CAND0" | jq -r '.confidence')" "medium-low"
assert_eq "a candidate is not human-gated" "$(echo "$CAND0" | jq -r '.human_gated')" "false"
assert_eq "a candidate carries its measurements" \
  "$(echo "$OUT" | jq -c '.candidates[0].metrics')" \
  '{"rule":"attribution/audit/rule-stamp-expired","stamp_date":"2025-01-01","as_of":"2026-08-28","window_days":180,"days_over":424}'
assert_eq "a repository with no origin is named by its absolute path" \
  "$(echo "$OUT" | jq -r '.repo')" "$(cd "$HREPO" && pwd -P)"

git -C "$HREPO" remote add origin git@github.com:example/stamps.git
assert_eq "a repository with an origin is named by its identity" \
  "$(handoff --repo "$HREPO" | jq -r '.repo')" "example/stamps"

for cred_url in 'https://user:s3cret@github.com/example/stamps.git' \
  'ftp://user:s3cret@host.example/example/stamps'; do
  git -C "$HREPO" remote set-url origin "$cred_url"
  assert_eq "an origin URL's userinfo never reaches the envelope ($cred_url)" \
    "$(handoff --repo "$HREPO" | jq -r '.repo')" "example/stamps"
done
for cred_url in 'https://user:s3cret@github.com' 'weird:user:s3cret@host'; do
  git -C "$HREPO" remote set-url origin "$cred_url"
  assert_eq "an origin with no usable path is named by the read root ($cred_url)" \
    "$(handoff --repo "$HREPO" | jq -r '.repo')" "$(cd "$HREPO" && pwd -P)"
done
git -C "$HREPO" remote set-url origin git@github.com:example/stamps.git

assert_eq "a relative file resolves against the read root" \
  "$(handoff --repo "$HREPO" docs/a.md | jq -r '.candidates[0].locations[0].path')" "docs/a.md"

OUT="$(handoff --repo "$HREPO" --trigger-less)"
validate_envelope "a trigger-less envelope" "$OUT"
assert_eq "--trigger-less adds its candidates to the envelope" \
  "$(echo "$OUT" | jq -r '[.candidates[] | select(.dimension == "rule-trigger-less-stamp")] | length')" "2"

echo 'Verified in June against the vendor page.' >>"$HREPO/docs/a.md"
OUT="$(handoff --repo "$HREPO")"
validate_envelope "a partial envelope" "$OUT"
assert_eq "an unparsed stamp makes the run partial" "$(echo "$OUT" | jq -r '.status')" "partial"
assert_eq "an unparsed stamp form is a gap" \
  "$(echo "$OUT" | jq -r '.gaps[0].code')" "unparsed-stamp-date"
assert_contains "the gap names where the unparsed stamp is" \
  "$(echo "$OUT" | jq -r '.gaps[0].detail')" "docs/a.md:5"
assert_eq "a partial run still carries its candidates" "$(echo "$OUT" | jq -r '.candidates | length')" "1"

RUN_A="$(handoff --repo "$HREPO" | jq -c 'del(.elapsed_ms)')"
RUN_B="$(handoff --repo "$HREPO" | jq -c 'del(.elapsed_ms)')"
assert_eq "repeat envelope runs agree apart from elapsed_ms" "$RUN_A" "$RUN_B"

NOREPO="$TEST_TMPDIR/not-a-repo"
mkdir -p "$NOREPO"
OUT="$(handoff --repo "$NOREPO")"
assert_exit "a read root outside git still exits 0" "$?" "0"
validate_envelope "a gap envelope" "$OUT"
assert_eq "a read root outside git is a gap" \
  "$(echo "$OUT" | jq -r '"\(.status) \(.gaps[0].code)"')" "gap not-a-repository"

EMPTYREPO="$TEST_TMPDIR/empty-repo"
mkdir -p "$EMPTYREPO"
git init -q "$EMPTYREPO" >/dev/null 2>&1
assert_eq "a repository with no markdown is a gap" \
  "$(handoff --repo "$EMPTYREPO" | jq -r '"\(.status) \(.gaps[0].code)"')" "gap no-markdown"

printf '%s\n' 'Verified 2020-01-01 against the page.' >"$TEST_TMPDIR/a=b.md"
assert_eq "a file name shaped like an awk assignment is scanned and reported as given" \
  "$(cd "$TEST_TMPDIR" && bash "$CHECK" --as-of "$AS_OF" a=b.md 2>&1 | jq -r '.findings[0].file')" "a=b.md"

assert_eq "a window with leading zeros is printed as a JSON number" \
  "$(bash "$CHECK" --as-of "$AS_OF" --expiry-days 030 "$DIR/dated.md" | grep -E 'expiry_days|window_days' | grep -cE '": 0')" "0"

for bad_date in 2026-13-45 2026-02-29 2026-00-10; do
  bash "$CHECK" --as-of "$bad_date" "$DIR/dated.md" >/dev/null 2>&1
  assert_exit "--as-of $bad_date is a usage error" "$?" "2"
done

LAYERED="$TEST_TMPDIR/layered"
mkdir -p "$LAYERED/docs/conventions"
git init -q "$LAYERED"
printf '%s\n' 'stamp_expiry_days: 30' 'trigger_less_stamp_check: true' >"$LAYERED/docs/conventions/attribution.yaml"
printf '%s\n' 'stamp_expiry_days: soon' 'trigger_less_stamp_check: maybe' >"$LAYERED/docs/conventions/attribution.local.yaml"
OUT="$(CLAUDE_PROJECT_DIR="$LAYERED" bash "$CHECK" --show-config)"
assert_contains "an invalid personal window keeps the team window" "$OUT" "stamp_expiry_days=30 (from"
assert_contains "an invalid personal trigger-less value keeps the team value" "$OUT" "trigger_less_stamp_check=true (from"

printf '\nPassed: %s  Failed: %s\n' "$((CASE_NUM - FAILED))" "$FAILED"
[[ "$FAILED" -eq 0 ]]
