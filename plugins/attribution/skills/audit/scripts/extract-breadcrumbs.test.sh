#!/usr/bin/env bash
# test-scope: docs/conventions/attribution.yaml
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EXTRACT="$SCRIPT_DIR/extract-breadcrumbs.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed (this suite reads the script's JSON product)" >&2
  exit 0
fi

# shellcheck source=plugins/attribution/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

DIR_A="$TEST_TMPDIR/topic"
DIR_B="$TEST_TMPDIR/other"
mkdir -p "$DIR_A" "$DIR_B"

{
  echo '# Notes'
  echo ''
  echo 'See [the skills doc](https://code.claude.com/docs/skills.md).'
  echo ''
  echo 'A bare link: https://example.com/page and prose after.'
  echo ''
  echo '> A quoted excerpt from somewhere upstream.'
  echo ''
  echo 'Verified 2026-08-12 against the live page.'
  echo ''
  echo '```bash'
  echo 'curl https://api.example.com/v1/thing'
  echo '```'
  echo ''
  echo 'An angle link: <https://angle.example.com/doc>.'
} >"$DIR_A/notes.md"

{
  echo '<!-- Vendored from https://github.com/acme/repo on 2026-07-01. -->'
  echo '# Copied page'
  echo ''
  echo 'Body text with no breadcrumb of its own.'
} >"$DIR_A/copied.md"

{
  echo '# Empty of breadcrumbs'
  echo ''
  echo 'Nothing to see here.'
} >"$DIR_A/bare.md"

{
  echo '<!-- provenance: https://paired.example.com/src -->'
  echo 'Fenced body line one.'
  echo 'Fenced body line two.'
  echo '<!-- /provenance -->'
  echo ''
  echo '<!--'
  echo 'Multi-line comment citing https://multi.example.com'
  echo 'as of 2026-01-05.'
  echo '-->'
} >"$DIR_A/fenced.md"

{
  echo '# Sibling'
  echo ''
  echo 'As of April 2022 this was accurate.'
  echo 'Changelog entry dated 2026-03-04.'
  echo 'Quote with a "straight quoted" span.'
} >"$DIR_B/sibling.md"

run() { bash "$EXTRACT" "$@"; }

FIRST_FILE='.directories[0].files[0]'

assert_stamp_lines_at() {
  assert_eq "$1" \
    "$(jq -r --argjson line "$3" "$FIRST_FILE | [.stamp_lines[] | select(.line == \$line)] | length" <<<"$2")" "$4"
}
assert_candidates_agree() {
  local candidates
  candidates="$(bash "$SCRIPT_DIR/check-stamps.sh" --as-of 2026-08-28 "$1" 2>/dev/null | jq -r '.counts.candidates')"
  assert_eq "$3" "$(jq -r "$FIRST_FILE | .stamp_lines | length" <<<"$2")" "$candidates"
  assert_eq "$4" "$candidates" "$5"
}

OUT="$(run --help 2>&1)"
assert_exit "--help exits 0" "$?" "0"
assert_contains "--help names the script" "$OUT" "extract-breadcrumbs.sh"

run --nope >/dev/null 2>&1
assert_exit "unknown argument exits 2" "$?" "2"

run >/dev/null 2>&1
assert_exit "no selector exits 2" "$?" "2"

run --dir "$DIR_A" --files "$DIR_B/sibling.md" >/dev/null 2>&1
assert_exit "both selectors together exit 2" "$?" "2"

run --dir "$TEST_TMPDIR/absent" >/dev/null 2>&1
assert_exit "a missing directory exits 2" "$?" "2"

run --files "$TEST_TMPDIR/absent.md" >/dev/null 2>&1
assert_exit "a missing file exits 2" "$?" "2"

OUT="$(run --dir "$DIR_A" 2>/dev/null)"
assert_exit "a clean run exits 0" "$?" "0"

echo "$OUT" | jq -e . >/dev/null 2>&1
assert_exit "stdout is valid JSON" "$?" "0"

assert_eq "--dir yields exactly one directory group" \
  "$(echo "$OUT" | jq -r '.directories | length')" "1"
assert_eq "the group lists every markdown sibling" \
  "$(echo "$OUT" | jq -r '.directories[0].files | length')" "4"
assert_contains "a file with no breadcrumbs is still listed" \
  "$(echo "$OUT" | jq -r '.directories[0].files[].file')" "bare.md"
assert_eq "the breadcrumb-free file carries empty arrays" \
  "$(echo "$OUT" | jq -r '.directories[0].files[] | select(.file | endswith("bare.md")) | (.urls | length) + (.fences | length) + (.stamp_lines | length)')" "0"

NOTES='.directories[0].files[] | select(.file | endswith("notes.md"))'

assert_eq "a markdown link URL is extracted" \
  "$(echo "$OUT" | jq -r "$NOTES | .urls[] | select(.line == 3) | .url")" \
  "https://code.claude.com/docs/skills.md"
assert_eq "a bare URL is extracted with its line" \
  "$(echo "$OUT" | jq -r "$NOTES | .urls[] | select(.line == 5) | .url")" \
  "https://example.com/page"
assert_eq "an angle-bracketed URL loses its delimiters" \
  "$(echo "$OUT" | jq -r "$NOTES | .urls[] | select(.line == 15) | .url")" \
  "https://angle.example.com/doc"
assert_eq "trailing sentence punctuation is not part of the URL" \
  "$(echo "$OUT" | jq -r "$NOTES | [.urls[] | select(.url | endswith(\".\"))] | length")" "0"

assert_eq "a URL inside a code fence is flagged as such" \
  "$(echo "$OUT" | jq -r "$NOTES | .urls[] | select(.line == 12) | .in_code_fence")" "true"
assert_eq "a URL in prose is not flagged as fenced" \
  "$(echo "$OUT" | jq -r "$NOTES | .urls[] | select(.line == 5) | .in_code_fence")" "false"

assert_eq "a stamp line is inventoried with its line number" \
  "$(echo "$OUT" | jq -r "$NOTES | .stamp_lines[] | select(.line == 9) | .line")" "9"
assert_contains "the stamp line carries its text" \
  "$(echo "$OUT" | jq -r "$NOTES | .stamp_lines[].text")" "Verified 2026-08-12"

assert_eq "a blockquote line is inventoried" \
  "$(echo "$OUT" | jq -r "$NOTES | .quote_lines[] | select(.line == 7) | .kind")" "blockquote"

SIB_OUT="$(run --files "$DIR_B/sibling.md" 2>/dev/null)"
assert_stamp_lines_at "a non-ISO stamp form is still inventoried" "$SIB_OUT" 3 1
assert_stamp_lines_at "a bare date with no stamp keyword is not a stamp line" "$SIB_OUT" 4 0

STRADDLE_DIR="$TEST_TMPDIR/straddle"
mkdir -p "$STRADDLE_DIR"
{
  printf '# Straddle\n\n'
  # shellcheck disable=SC2016 # fixture text lifted verbatim from the corpus
  printf '  synced set (verified against the `chore: sync standards components` history on 2026-07-30), so\n\n'
  # shellcheck disable=SC2016 # same literal fixture text, date shifted past the window.
  printf '  synced set (verified against the `chore: sync standards componentsxxxx` history on 2026-07-30), so\n'
} >"$STRADDLE_DIR/straddle.md"

STRADDLE_OUT="$(run --files "$STRADDLE_DIR/straddle.md" 2>/dev/null)"
assert_stamp_lines_at "a stamp whose date straddles the window end is inventoried" "$STRADDLE_OUT" 3 1
assert_stamp_lines_at "a date starting past the window is still not a stamp" "$STRADDLE_OUT" 5 0

MAY_DIR="$TEST_TMPDIR/may"
mkdir -p "$MAY_DIR"
write_stamp_fixture modal-may "$MAY_DIR/modal-may.md"

MAY_OUT="$(run --files "$MAY_DIR/modal-may.md" 2>/dev/null)"
assert_stamp_lines_at "a modal \"may\" after a stamp keyword is not a stamp line" "$MAY_OUT" 3 0
assert_stamp_lines_at "a modal \"may\" at the end of a clause is not a stamp line either" "$MAY_OUT" 6 0
assert_stamp_lines_at "a real May stamp is still inventoried" "$MAY_OUT" 4 1
assert_stamp_lines_at "a day-first May stamp is still inventoried" "$MAY_OUT" 5 1

assert_candidates_agree "$MAY_DIR/modal-may.md" "$MAY_OUT" \
  "both scripts agree on which May lines are candidates" "and they agree on two" "2"

DIGITLESS_DIR="$TEST_TMPDIR/digitless-may"
mkdir -p "$DIGITLESS_DIR"
write_stamp_fixture digitless-may "$DIGITLESS_DIR/digitless-may.md"

DIGITLESS_OUT="$(run --files "$DIGITLESS_DIR/digitless-may.md" 2>/dev/null)"
assert_stamp_lines_at "a digitless May stamp is inventoried" "$DIGITLESS_OUT" 3 1
assert_stamp_lines_at "a digitless May stamp mid-sentence is inventoried" "$DIGITLESS_OUT" 4 1
assert_stamp_lines_at "a digitless May stamp after a preposition is inventoried" "$DIGITLESS_OUT" 5 1
assert_stamp_lines_at "the lowercase modal is still not a stamp line" "$DIGITLESS_OUT" 6 0
assert_stamp_lines_at "an ALL-CAPS modal is not a stamp line either" "$DIGITLESS_OUT" 7 0
assert_stamp_lines_at "a digit rescues an ALL-CAPS May date" "$DIGITLESS_OUT" 8 1
assert_stamp_lines_at "\"Maybe\" is not a May date" "$DIGITLESS_OUT" 9 0
assert_stamp_lines_at "a capitalized modal opening a sentence over-reports, by design" "$DIGITLESS_OUT" 10 1

assert_candidates_agree "$DIGITLESS_DIR/digitless-may.md" "$DIGITLESS_OUT" \
  "both scripts agree on which digitless May lines are candidates" "and they agree on five" "5"

SLACK_DIR="$TEST_TMPDIR/slack-may"
mkdir -p "$SLACK_DIR"
write_stamp_fixture slack-may "$SLACK_DIR/slack-may.md"

SLACK_OUT="$(run --files "$SLACK_DIR/slack-may.md" 2>/dev/null)"
assert_stamp_lines_at "a digitless May stamp is inventoried on its own" "$SLACK_OUT" 3 1
assert_stamp_lines_at "a stray digit-adjacent \"may\" out in the slack does not remove the stamp line" "$SLACK_OUT" 4 1

assert_candidates_agree "$SLACK_DIR/slack-may.md" "$SLACK_OUT" \
  "both scripts agree on the May line carrying a slack signal" "and they agree on two, not on zero" "2"

YEAR_DIR="$TEST_TMPDIR/year-shapes"
mkdir -p "$YEAR_DIR"
write_stamp_fixture year-shapes "$YEAR_DIR/year-shapes.md"

YEAR_OUT="$(run --files "$YEAR_DIR/year-shapes.md" 2>/dev/null)"
assert_eq "only the five dated lines are stamp lines" \
  "$(echo "$YEAR_OUT" | jq -r "$FIRST_FILE | [.stamp_lines[].line] | join(\",\")")" "7,8,9,10,11"

assert_candidates_agree "$YEAR_DIR/year-shapes.md" "$YEAR_OUT" \
  "both scripts agree on the year-shapes candidates" "and they agree on five" "5"

BOUND_DIR="$TEST_TMPDIR/word-bounds"
mkdir -p "$BOUND_DIR"
{
  echo '# Word bounds'
  echo ''
  echo 'Verified the unmarched rows against the table.'
  echo 'Checked the codec: it decodes.'
  echo 'Verified to our dismay: 3 rows were wrong.'
  echo 'Verified build r12026-01-05 against the page.'
  echo 'Verified path a1/2/3 against the page.'
  echo 'Verified March 2026 against the vendor page.'
  echo 'Checked on 2026-01-05 against the page.'
  echo 'Verified on 1/2/2026 against the page.'
} >"$BOUND_DIR/word-bounds.md"

BOUND_OUT="$(run --files "$BOUND_DIR/word-bounds.md" 2>/dev/null)"
assert_eq "a date token must start a word to make a stamp line" \
  "$(echo "$BOUND_OUT" | jq -r "$FIRST_FILE | [.stamp_lines[].line] | join(\",\")")" "8,9,10"

assert_candidates_agree "$BOUND_DIR/word-bounds.md" "$BOUND_OUT" \
  "both scripts agree on the word-bounds candidates" "and they agree on three" "3"

COPIED='.directories[0].files[] | select(.file | endswith("copied.md"))'
assert_eq "an HTML comment carrying a URL is a fence" \
  "$(echo "$OUT" | jq -r "$COPIED | .fences[0].source_url")" "https://github.com/acme/repo"
assert_eq "the fence carries its ISO date" \
  "$(echo "$OUT" | jq -r "$COPIED | .fences[0].date")" "2026-07-01"
assert_eq "a single-comment fence starts and ends on its own line" \
  "$(echo "$OUT" | jq -r "$COPIED | .fences[0] | \"\\(.start_line)-\\(.end_line)\"")" "1-1"

FENCED='.directories[0].files[] | select(.file | endswith("fenced.md"))'
assert_eq "a paired fence spans to its closing comment" \
  "$(echo "$OUT" | jq -r "$FENCED | .fences[] | select(.start_line == 1) | .end_line")" "4"
assert_eq "a paired fence keeps its source URL" \
  "$(echo "$OUT" | jq -r "$FENCED | .fences[] | select(.start_line == 1) | .source_url")" \
  "https://paired.example.com/src"
assert_eq "a fence with no date reports null" \
  "$(echo "$OUT" | jq -r "$FENCED | .fences[] | select(.start_line == 1) | .date")" "null"
assert_eq "a multi-line comment spans its own extent" \
  "$(echo "$OUT" | jq -r "$FENCED | .fences[] | select(.start_line == 6) | .end_line")" "9"
assert_eq "a multi-line fence finds the date inside it" \
  "$(echo "$OUT" | jq -r "$FENCED | .fences[] | select(.start_line == 6) | .date")" "2026-01-05"

MULTI="$(run --files "$DIR_A/notes.md" "$DIR_B/sibling.md" 2>/dev/null)"
assert_eq "--files groups by directory" \
  "$(echo "$MULTI" | jq -r '.directories | length')" "2"
assert_eq "each group carries only its own files" \
  "$(echo "$MULTI" | jq -r '[.directories[].files | length] | add')" "2"
assert_contains "the group names its directory" \
  "$(echo "$MULTI" | jq -r '.directories[].dir')" "topic"

assert_eq "--dir does not recurse into subdirectories" \
  "$(run --dir "$TEST_TMPDIR" 2>/dev/null | jq -r '.directories[0].files | length')" "0"

assert_eq "counts.files matches the listed files" \
  "$(echo "$OUT" | jq -r '.counts.files == ([.directories[].files | length] | add)')" "true"
assert_eq "counts.urls matches the extracted URLs" \
  "$(echo "$OUT" | jq -r '.counts.urls == ([.directories[].files[].urls | length] | add)')" "true"
assert_eq "counts.directories matches the groups" \
  "$(echo "$OUT" | jq -r '.counts.directories == (.directories | length)')" "true"

assert_eq "repeat runs produce identical output" "$OUT" "$(run --dir "$DIR_A" 2>/dev/null)"

ESC_DIR="$TEST_TMPDIR/esc"
mkdir -p "$ESC_DIR"
{
  echo '# Escaping'
  # portability-ok: literal fixture prose carrying a backslash, asserted through the script's
  echo 'Verified 2026-02-02 against "the quoted source" and a back\slash.'
} >"$ESC_DIR/esc.md"
ESC_OUT="$(run --dir "$ESC_DIR" 2>/dev/null)"
echo "$ESC_OUT" | jq -e . >/dev/null 2>&1
assert_exit "quotes and backslashes in text stay valid JSON" "$?" "0"
# portability-ok: the \s is the fixture's literal document text round-tripping through the
assert_contains "the escaped text round-trips" \
  "$(echo "$ESC_OUT" | jq -r '.directories[0].files[0].stamp_lines[0].text')" 'back\slash'

EMPTY_DIR="$TEST_TMPDIR/empty-only"
mkdir -p "$EMPTY_DIR"
: >"$EMPTY_DIR/blank.md"
EMPTY_OUT="$(run --files "$DIR_B/sibling.md" "$EMPTY_DIR/blank.md" "$DIR_A/bare.md" 2>/dev/null)"
assert_eq "groups are ordered by directory name" \
  "$(echo "$EMPTY_OUT" | jq -r '[.directories[].dir | split("/") | last] | join(",")')" \
  "empty-only,other,topic"
assert_eq "a group holding only an empty file is still listed, with no file entries" \
  "$(echo "$EMPTY_OUT" | jq -r '.directories[0].files | length')" "0"
assert_eq "an empty file still counts toward counts.files" \
  "$(echo "$EMPTY_OUT" | jq -r '.counts.files')" "3"

SHIM_DIR="$TEST_TMPDIR/shim"
mkdir -p "$SHIM_DIR"
REAL_AWK="$(command -v awk)"
printf '#!/usr/bin/env bash\necho x >>"%s"\nexec "%s" "$@"\n' \
  "$TEST_TMPDIR/awk-calls" "$REAL_AWK" >"$SHIM_DIR/awk"
chmod +x "$SHIM_DIR/awk"
: >"$TEST_TMPDIR/awk-calls"
PATH="$SHIM_DIR:$PATH" bash "$EXTRACT" --files "$DIR_A/notes.md" "$DIR_B/sibling.md" \
  "$STRADDLE_DIR/straddle.md" "$MAY_DIR/modal-may.md" >/dev/null 2>&1
assert_eq "four directory groups are extracted in a single awk pass" \
  "$(wc -l <"$TEST_TMPDIR/awk-calls" | tr -d ' ')" "1"

CONTROL_DIR="$TEST_TMPDIR/"$'control\x01dir'
mkdir -p "$CONTROL_DIR"
printf '%s\n' 'Verified 2020-01-01 against the page.' >"$CONTROL_DIR/a=b.md"
assert_eq "a file name shaped like an awk assignment is read and reported as given" \
  "$(cd "$CONTROL_DIR" && bash "$EXTRACT" --files a=b.md | jq -c '[.directories[0].files[0].file, .counts.stamp_lines]')" '["a=b.md",1]'
assert_eq "the same file given in several spellings is reported as given each time" \
  "$(cd "$CONTROL_DIR" && bash "$EXTRACT" --files ./a=b.md .//.//a=b.md .//a=b.md a=b.md | jq -c '[.directories[].files[].file]')" \
  '["./a=b.md",".//a=b.md","a=b.md",".//.//a=b.md"]'
assert_eq "a control character in a directory name is escaped, not replaced" \
  "$(bash "$EXTRACT" --dir "$CONTROL_DIR" | jq -c '.directories[0].dir | endswith("/control\u0001dir")')" "true"

PARTIAL="$TEST_TMPDIR/partial"
mkdir -p "$PARTIAL"
cp "$SCRIPT_DIR/lib.sh" "$EXTRACT" "$PARTIAL/"
bash "$PARTIAL/extract-breadcrumbs.sh" --dir "$DIR_A" >/dev/null 2>&1
assert_eq "a copy without its awk program refuses to report" "$?" "2"

finish
