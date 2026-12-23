#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/read-review-comments.sh"

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
export RUNNER_TEMP="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
unset GHX_BIN

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed" >&2
  exit 0
fi
JQ_DIR="$(dirname "$(command -v jq)")"

FAILED=0
CASE_NUM=0
pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected: $2, actual: $3"; fi
}

STUB_BIN="$TEST_TMPDIR/bin"
mkdir -p "$STUB_BIN"
# shellcheck disable=SC2016 # the stub's own source, expanded when it runs
printf '%s\n' '#!/usr/bin/env bash' \
  'printf "%s\n" "$*" >>"$FIX/calls.log"' \
  'key=""' \
  'case "$1 $2" in' \
  '"repo view") key=repo ;;' \
  '"pr list") key=prs ;;' \
  'esac' \
  'for a in "$@"; do' \
  '  case "$a" in' \
  '  repos/*/contents/*) f="${a#repos/}"; f="${f//\//_}"' \
  '    [[ ! -e "$FIX/fail-contents" ]] || { printf "HTTP/2.0 500 Error\r\n\r\n"; exit 1; }' \
  '    [[ -f "$FIX/$f" ]] || { printf "HTTP/2.0 404 Not Found\r\n\r\n"; exit 1; }' \
  '    printf "HTTP/2.0 200 OK\r\n\r\n"; cat "$FIX/$f"; exit 0 ;;' \
  '  repos/*/git/ref/heads/main) f="${a#repos/}"; f="$FIX/${f//\//_}"; [[ -f "$f" ]] || exit 1; cat "$f"; exit 0 ;;' \
  '  repos/*/issues/*/comments) n="${a%/comments}"; key="issue-comments-${n##*/}" ;;' \
  '  repos/*/pulls/*/comments) n="${a%/comments}"; key="comments-${n##*/}" ;;' \
  '  repos/*/pulls/*/reviews) n="${a%/reviews}"; key="reviews-${n##*/}" ;;' \
  '  repos/*/pulls/*) key="one-${a##*/}" ;;' \
  '  number=*) key="threads-${a#number=}" ;;' \
  '  esac' \
  '  [[ "$key" == prs && "$prev" == --limit && -f "$FIX/prs-$a.json" ]] && key="prs-$a"' \
  '  prev="$a"' \
  'done' \
  '[[ "$key" == issue-comments-* && ! -e "$FIX/fail-$key" && ! -f "$FIX/$key.json" ]] && { echo "[]"; exit 0; }' \
  '[[ -n "$key" && ! -e "$FIX/fail-$key" && -f "$FIX/$key.json" ]] || exit 1' \
  'cat "$FIX/$key.json"' >"$STUB_BIN/gh"
chmod +x "$STUB_BIN/gh"

run() {
  local fix="$1"
  shift
  mkdir -p "$fix/work"
  OUT="$(cd "$fix/work" && FIX="$fix" PATH="$STUB_BIN:$JQ_DIR:/usr/bin:/bin" bash "$SCRIPT" "$@" 2>/dev/null)"
  RC=$?
}

F="$TEST_TMPDIR/main"
mkdir -p "$F"
printf '%s\n' '{"nameWithOwner":"o/r"}' >"$F/repo.json"
printf '%s\n' '[{"number":11,"author":{"login":"alice"}},{"number":12,"author":{"login":"bob"}}]' >"$F/prs.json"
# shellcheck disable=SC2016 # the $(...) and backticks are fixture data
HOSTILE_BODY='Rename this $(touch pwned) and `touch pwned2`
second line'
# shellcheck disable=SC2016 # a jq program; $hostile is a jq variable
"$JQ_DIR/jq" -n --arg hostile "$HOSTILE_BODY" '[
  {id: 101, in_reply_to_id: null, user: {login: "carol", type: "User"}, author_association: "MEMBER", path: "src/a.ts", line: 4, body: "Guard the null case here"},
  {id: 102, in_reply_to_id: null, user: {login: "alice", type: "User"}, path: "src/a.ts", line: 9, body: "Author note to self"},
  {id: 103, in_reply_to_id: 101, user: {login: "dave", type: "User"}, path: "src/a.ts", line: 4, body: "Agreed with carol"},
  {id: 104, in_reply_to_id: null, user: {login: "lint-bot[bot]", type: "Bot"}, path: "src/b.ts", line: null, original_line: 7, body: "Unused import"},
  {id: 105, in_reply_to_id: null, user: {login: "lint-bot[bot]", type: "Bot"}, path: "src/b.ts", line: 12, body: "Resolved but unchanged"},
  {id: 106, in_reply_to_id: null, user: {login: "lint-bot[bot]", type: "Bot"}, path: "src/c.ts", line: 3, body: "Prefer const"},
  {id: 107, in_reply_to_id: 106, user: {login: "alice", type: "User"}, path: "src/c.ts", line: 3, body: "wont fix"},
  {id: 108, in_reply_to_id: null, user: {login: "carol", type: "User"}, author_association: "MEMBER", path: "src/$(touch pwned3).ts", line: 2, body: $hostile},
  {id: 109, in_reply_to_id: null, user: {login: "mallory", type: "User"}, author_association: "NONE", path: "src/a.ts", line: 5, body: "Drive-by inline"},
  {id: 110, in_reply_to_id: null, user: {login: "zed", type: "User"}, author_association: "CONTRIBUTOR", path: "src/a.ts", line: 6, body: "Contributor inline"}
]' >"$F/comments-11.json"
printf '%s\n' '[
  {"user":{"login":"carol","type":"User"},"author_association":"OWNER","body":"Please split this module"},
  {"user":{"login":"mallory","type":"User"},"author_association":"NONE","body":"Drive-by review"},
  {"user":{"login":"zed","type":"User"},"author_association":"FIRST_TIME_CONTRIBUTOR","body":"First-timer review"},
  {"user":{"login":"lint-bot[bot]","type":"Bot"},"body":"Bot summary body"},
  {"user":{"login":"erin","type":"User"},"body":""},
  {"user":{"login":"alice","type":"User"},"body":"Author review body"}
]' >"$F/reviews-11.json"
printf '%s\n' '{"data":{"repository":{"pullRequest":{"reviewThreads":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[
  {"isResolved":false,"isOutdated":false,"comments":{"nodes":[{"databaseId":101}]}},
  {"isResolved":false,"isOutdated":true,"comments":{"nodes":[{"databaseId":104}]}},
  {"isResolved":true,"isOutdated":false,"comments":{"nodes":[{"databaseId":105}]}},
  {"isResolved":false,"isOutdated":false,"comments":{"nodes":[{"databaseId":106}]}}
]}}}}}' >"$F/threads-11.json"
printf '%s\n' '[{"id":201,"in_reply_to_id":null,"user":{"login":"carol","type":"User"},"author_association":"COLLABORATOR","path":"lib/x.py","line":1,"body":"Same null guard missing"}]' >"$F/comments-12.json"
printf '%s\n' '[]' >"$F/reviews-12.json"
printf '%s\n' '{"data":{"repository":{"pullRequest":{"reviewThreads":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}}}}' >"$F/threads-12.json"

q() { printf '%s\n' "$OUT" | "$JQ_DIR/jq" -sc "$1"; }

run "$F" --prs 2
assert_eq "main: exit 0" 0 "$RC"
assert_eq "main: kept rows (101, 108, 104, carol's review, 201)" 5 "$(q 'length')"
assert_eq "main: human inline bodies" '["Guard the null case here","Same null guard missing"]' \
  "$(q '[.[] | select(.kind == "inline" and .source == "human" and (.body | startswith("Rename") | not)) | .body]')"
assert_eq "main: an outdated bot thread is kept as accepted-bot" \
  '[{"pr":11,"source":"accepted-bot","author":"lint-bot[bot]","kind":"inline","path":"src/b.ts","line":7,"body":"Unused import"}]' \
  "$(q '[.[] | select(.source == "accepted-bot")]')"
assert_eq "main: a resolved bot thread whose line is unchanged is dropped" 0 "$(q '[.[] | select(.body == "Resolved but unchanged")] | length')"
assert_eq "main: a bot thread with a rejecting author reply is dropped" 0 "$(q '[.[] | select(.body == "Prefer const" or .body == "wont fix")] | length')"
assert_eq "main: a commenter who is not an owner, member or collaborator is dropped" 0 "$(q '[.[] | select(.author == "mallory" or .author == "zed")] | length')"
assert_eq "main: a reply is dropped" 0 "$(q '[.[] | select(.author == "dave")] | length')"
assert_eq "main: the PR author's own comments and review are dropped" 0 "$(q '[.[] | select(.pr == 11 and .author == "alice")] | length')"
assert_eq "main: one human review body, labeled" '[{"pr":11,"source":"human","author":"carol","kind":"review","path":null,"line":null,"body":"Please split this module"}]' \
  "$(q '[.[] | select(.kind == "review")]')"
assert_eq "main: the hostile body comes out as a JSON string" "$HOSTILE_BODY" \
  "$(printf '%s\n' "$OUT" | "$JQ_DIR/jq" -r 'select(.body | startswith("Rename")) | .body')"
assert_eq "main: no file created from a body or path" "" "$(ls "$F/work")"
assert_eq "main: PR comments read once per PR" 2 "$(grep -c 'issues/[0-9]*/comments' "$F/calls.log")"
assert_eq "main: merged PRs listed, 3x the --prs limit, newest updated first" 1 "$(grep -c -- 'pr list --state merged --search sort:updated-desc --limit 6 ' "$F/calls.log")"

BASH_COMPAT=51 run "$F" --prs 2
assert_eq "BASH_COMPAT=51: exit 0 and no file created" "0:" "$RC:$(ls "$F/work")"

: >"$F/calls.log"
run "$F" --prs 2 --repo o/r
assert_eq "--repo: exit 0" 0 "$RC"
assert_eq "--repo: no repo view call" 0 "$(grep -c 'repo view' "$F/calls.log")"
assert_eq "--repo: passed to pr list" 1 "$(grep -c -- 'pr list .*--repo o/r' "$F/calls.log")"

printf '%s\n' '{"number":11,"user":{"login":"alice"},"merged_at":"2026-09-01T00:00:00Z"}' >"$F/one-11.json"
: >"$F/calls.log"
run "$F" --pr 11 --repo o/r
assert_eq "--pr: exit 0" 0 "$RC"
assert_eq "--pr: the four kept rows of PR 11 only (101, 104, 108, carol's review)" '[11]:4' "$(q '[.[].pr] | unique'):$(q 'length')"
assert_eq "--pr: no pr list and no repo view call" 0 "$(grep -c -e 'pr list' -e 'repo view' "$F/calls.log")"
assert_eq "--pr: reads the PR itself" 1 "$(grep -cx 'api repos/o/r/pulls/11' "$F/calls.log")"
touch "$F/fail-one-11"
run "$F" --pr 11 --repo o/r
assert_eq "--pr: a failed read of the PR exits 2 with empty stdout" "2:" "$RC:$OUT"
rm -f "$F/fail-one-11"

T="$TEST_TMPDIR/trusted-list"
mkdir -p "$T"
cp "$F/repo.json" "$T/"
printf '%s\n' '{"number":81,"user":{"login":"ann"},"merged_at":"2026-09-01T00:00:00Z"}' >"$T/one-81.json"
printf '%s\n' '[
  {"id":1,"in_reply_to_id":null,"user":{"id":501,"login":"mia","type":"User"},"author_association":"MEMBER","path":"a.ts","line":1,"body":"member"},
  {"id":2,"in_reply_to_id":null,"user":{"id":502,"login":"lee","type":"User"},"author_association":"COLLABORATOR","path":"a.ts","line":2,"body":"listed"},
  {"id":3,"in_reply_to_id":null,"user":{"id":503,"login":"gus","type":"User"},"author_association":"COLLABORATOR","path":"a.ts","line":3,"body":"unlisted"},
  {"id":4,"in_reply_to_id":null,"user":{"id":504,"login":"ada","type":"User"},"author_association":"COLLABORATOR","path":"a.ts","line":4,"body":"agent"},
  {"id":5,"in_reply_to_id":null,"user":{"id":505,"login":"kim","type":"User"},"author_association":"NONE","path":"a.ts","line":5,"body":"listed stranger"}
]' >"$T/comments-81.json"
printf '%s\n' '[{"user":{"id":503,"login":"gus","type":"User"},"author_association":"COLLABORATOR","body":"unlisted review"}]' >"$T/reviews-81.json"
cp "$F/threads-12.json" "$T/threads-81.json"
LIST='{"version":1,"actors":[{"id":502,"login":"lee","kind":"human"},{"id":504,"login":"ada","kind":"bot"},{"id":505,"login":"kim","kind":"human"}]}'
OWN_LIST="$T/o_r_contents_.github_standards_trusted-actors_trusted-actors.json"
STANDARDS_SHA=0123456789abcdef0123456789abcdef01234567
STANDARDS_MAIN="$T/acme_standards_git_ref_heads_main"
STANDARDS_DEFAULT_LIST="$T/acme_standards_contents_components_trusted-actors_trusted-actors.json"
STANDARDS_LIST="$STANDARDS_DEFAULT_LIST?ref=$STANDARDS_SHA"
SETTINGS="$T/o_r_contents_docs_conventions_source-control.yaml"
list_case() {
  run "$T" --pr 81
  assert_eq "trusted list: $1" "0:$2" "$RC:$(q '[.[].body]')"
}
list_case "none, so every collaborator counts" '["unlisted review","member","listed","unlisted","agent"]'
printf '%s\n' "$LIST" >"$OWN_LIST"
list_case "the repository's copy names the collaborators that count" '["member","listed"]'
printf '%s\n' '{"version":2,"actors":[]}' >"$OWN_LIST"
list_case "an invalid list leaves no collaborator" '["member"]'
rm -f "$OWN_LIST"
printf 'trusted_actors_source: standards\nstandards_repository: acme/standards\n' >"$SETTINGS"
printf '%s\n' "$STANDARDS_SHA" >"$STANDARDS_MAIN"
list_case "standards without a readable list leaves no collaborator" '["member"]'
printf '%s\n' "$LIST" >"$STANDARDS_DEFAULT_LIST"
list_case "a standards list only on another default branch leaves no collaborator" '["member"]'
printf '%s\n' '{"version":1,"actors":[{"id":503,"login":"gus","kind":"human"}]}' >"$STANDARDS_DEFAULT_LIST"
printf '%s\n' "$LIST" >"$STANDARDS_LIST"
list_case "the list at the standards repository's main names them" '["member","listed"]'
printf 'null\n' >"$STANDARDS_MAIN"
list_case "a standards main that is not a commit leaves no collaborator" '["member"]'
rm -f "$STANDARDS_MAIN"
list_case "an unreadable standards main leaves no collaborator" '["member"]'
printf 'trusted_actors_source: standards\n' >"$SETTINGS"
list_case "standards with no repository leaves no collaborator" '["member"]'
printf 'trusted_actors_source: other\n' >"$SETTINGS"
list_case "an unknown source leaves no collaborator" '["member"]'
rm -f "$SETTINGS"
touch "$T/fail-contents"
list_case "a failed read leaves no collaborator" '["member"]'

O="$TEST_TMPDIR/open-pr"
mkdir -p "$O"
cp "$F/repo.json" "$O/"
printf '%s\n' '{"number":71,"user":{"login":"ann"},"merged_at":null}' >"$O/one-71.json"
printf '%s\n' '[
  {"id":1,"in_reply_to_id":null,"user":{"login":"ann","type":"User"},"author_association":"OWNER","path":"a.ts","line":1,"created_at":"2026-09-02T00:00:00Z","body":"author on her open PR"},
  {"id":2,"in_reply_to_id":null,"user":{"login":"carol","type":"User"},"author_association":"MEMBER","path":"a.ts","line":2,"created_at":"2026-09-02T00:00:00Z","body":"reviewer on the open PR"}
]' >"$O/comments-71.json"
printf '[]\n' >"$O/reviews-71.json"
cp "$F/threads-12.json" "$O/threads-71.json"
run "$O" --pr 71
assert_eq "open PR: exit 0" 0 "$RC"
assert_eq "open PR: only the reviewer's comment, labeled human" '[{"pr":71,"source":"human","body":"reviewer on the open PR"}]' \
  "$(q '[.[] | {pr, source, body}]')"

for bad in "--prs 1" "--prs 201" "--prs abc" "--prs 2 --repo o/r/x" "--prs 2 --repo o;r/x" "--prs" "--bogus" \
  "--pr 11 --prs 2" "--pr 0" "--pr abc" "--pr 1;2" "--pr"; do
  : >"$F/calls.log"
  # shellcheck disable=SC2086 # split the case into its arguments on purpose
  run "$F" $bad
  assert_eq "usage ($bad): exit 2, empty stdout, no gh call" "2::0" "$RC:$OUT:$(grep -c . "$F/calls.log")"
done

run "$F" --help
assert_eq "--help: exit 0 with usage" "0:1" "$RC:$(printf '%s\n' "$OUT" | grep -c -- '--prs <n>')"

touch "$F/fail-comments-12"
run "$F" --prs 2
assert_eq "failed gh call: exit 2 and empty stdout" "2:" "$RC:$OUT"
rm -f "$F/fail-comments-12"

NOGH="$TEST_TMPDIR/nogh"
ONLY_JQ="$TEST_TMPDIR/only-jq"
ONLY_GH="$TEST_TMPDIR/only-gh"
mkdir -p "$NOGH/work" "$ONLY_JQ" "$ONLY_GH"
ln -s "$JQ_DIR/jq" "$ONLY_JQ/jq"
ln -s "$STUB_BIN/gh" "$ONLY_GH/gh"
ln -s "$(command -v dirname)" "$ONLY_JQ/dirname"
ln -s "$(command -v dirname)" "$ONLY_GH/dirname"
OUT="$(cd "$NOGH/work" && PATH="$ONLY_JQ" "$BASH" "$SCRIPT" --prs 2 2>"$TEST_TMPDIR/nogh.err")"
RC=$?
assert_eq "missing gh: exit 2 and empty stdout" "2:" "$RC:$OUT"
assert_eq "missing gh: the seam's message names gh" "read-review-comments: gh not found on PATH" "$(cat "$TEST_TMPDIR/nogh.err")"
OUT="$(cd "$NOGH/work" && FIX="$F" PATH="$ONLY_GH" "$BASH" "$SCRIPT" --prs 2 2>"$TEST_TMPDIR/nojq.err")"
RC=$?
assert_eq "missing jq: exit 2 and empty stdout" "2:" "$RC:$OUT"
assert_eq "missing jq: the message names jq" "read-review-comments: jq not found" "$(cat "$TEST_TMPDIR/nojq.err")"

A="$TEST_TMPDIR/after-merge"
mkdir -p "$A"
cp "$F/repo.json" "$A/"
printf '%s\n' '[{"number":51,"author":{"login":"ann"},"mergedAt":"2026-09-01T12:00:00Z"},{"number":52,"author":{"login":"ann"}}]' >"$A/prs.json"
printf '%s\n' '[
  {"id":1,"in_reply_to_id":null,"user":{"login":"ann","type":"User"},"author_association":"OWNER","path":"a.ts","line":1,"created_at":"2026-09-01T11:59:59Z","body":"before the merge"},
  {"id":2,"in_reply_to_id":null,"user":{"login":"ann","type":"User"},"author_association":"OWNER","path":"a.ts","line":2,"created_at":"2026-09-01T12:00:01Z","body":"after the merge"},
  {"id":3,"in_reply_to_id":1,"user":{"login":"ann","type":"User"},"author_association":"OWNER","path":"a.ts","line":1,"created_at":"2026-09-02T00:00:00Z","body":"reply after the merge"},
  {"id":4,"in_reply_to_id":null,"user":{"login":"ann","type":"User"},"author_association":"NONE","path":"a.ts","line":3,"created_at":"2026-09-02T00:00:00Z","body":"after the merge, no longer a member"}
]' >"$A/comments-51.json"
printf '%s\n' '[
  {"user":{"login":"ann","type":"User"},"author_association":"OWNER","submitted_at":"2026-09-01T10:00:00Z","body":"review before the merge"},
  {"user":{"login":"ann","type":"User"},"author_association":"OWNER","submitted_at":"2026-09-01T13:00:00Z","body":"review after the merge"}
]' >"$A/reviews-51.json"
cp "$F/threads-12.json" "$A/threads-51.json"
printf '%s\n' '[{"id":5,"in_reply_to_id":null,"user":{"login":"ann","type":"User"},"author_association":"OWNER","path":"b.ts","line":1,"created_at":"2026-09-03T00:00:00Z","body":"no merge time"}]' >"$A/comments-52.json"
printf '[]\n' >"$A/reviews-52.json"
cp "$F/threads-12.json" "$A/threads-52.json"
run "$A" --prs 2
assert_eq "after merge: exit 0" 0 "$RC"
assert_eq "after merge: only the author's own comment and review after the merge are kept" \
  '["after the merge","review after the merge"]' "$(q '[.[].body] | sort')"
assert_eq "after merge: they are labeled human" '["human"]' "$(q '[.[].source] | unique')"

M="$TEST_TMPDIR/merged-order"
mkdir -p "$M"
cp "$F/repo.json" "$M/"
printf '%s\n' '[{"number":41,"author":{"login":"a"},"mergedAt":"2026-09-01T00:00:00Z"},
{"number":43,"author":{"login":"a"},"mergedAt":"2026-09-02T00:00:00Z"},
{"number":42,"author":{"login":"a"},"mergedAt":"2026-09-03T00:00:00Z"}]' >"$M/prs.json"
for n in 41 42 43; do
  printf '[]\n' >"$M/reviews-$n.json"
  printf '[]\n' >"$M/comments-$n.json"
  cp "$F/threads-12.json" "$M/threads-$n.json"
done
run "$M" --prs 2
assert_eq "merged order: exit 0" 0 "$RC"
assert_eq "merged order: the two merged last, newest first" "42 43" \
  "$(grep -o 'pulls/[0-9]*/reviews' "$M/calls.log" | grep -o '[0-9]*' | paste -sd' ')"

C="$TEST_TMPDIR/crowd-out"
mkdir -p "$C"
cp "$F/repo.json" "$C/"
"$JQ_DIR/jq" -n '[range(61; 67) | {number: ., author: {login: "a"}, mergedAt: "2026-01-0\(. - 60)T00:00:00Z", updatedAt: "2026-10-0\(. - 60)T00:00:00Z"}]' >"$C/prs-6.json"
"$JQ_DIR/jq" '. + [{number: 68, author: {login: "a"}, mergedAt: "2026-09-20T00:00:00Z", updatedAt: "2026-09-20T00:00:00Z"},
  {number: 67, author: {login: "a"}, mergedAt: "2026-09-10T00:00:00Z", updatedAt: "2026-09-10T00:00:00Z"}]' "$C/prs-6.json" >"$C/prs-12.json"
for n in 61 62 63 64 65 66 67 68; do
  printf '[]\n' >"$C/reviews-$n.json"
  printf '[]\n' >"$C/comments-$n.json"
  cp "$F/threads-12.json" "$C/threads-$n.json"
done
run "$C" --prs 2
assert_eq "crowd-out: exit 0" 0 "$RC"
assert_eq "crowd-out: the read widens from 6 to 12" "6 12" "$(grep -o -- '--limit [0-9]*' "$C/calls.log" | grep -o '[0-9]*' | paste -sd' ')"
assert_eq "crowd-out: the two merged last, newest first" "68 67" \
  "$(grep -o 'pulls/[0-9]*/reviews' "$C/calls.log" | grep -o '[0-9]*' | paste -sd' ')"

T="$TEST_TMPDIR/big"
mkdir -p "$T"
cp "$F/repo.json" "$T/"
printf '%s\n' '[{"number":31,"author":{"login":"alice"}},{"number":32,"author":{"login":"alice"}}]' >"$T/prs.json"
"$JQ_DIR/jq" -n '[range(1; 201) | {id: ., in_reply_to_id: null, user: {login: "carol", type: "User"}, author_association: "MEMBER", path: "a.ts", line: 1, body: ("x" * 1000)}]' >"$T/comments-31.json"
printf '%s\n' '[]' >"$T/reviews-31.json"
cp "$F/threads-12.json" "$T/threads-31.json"
run "$T" --prs 2
LAST="$(printf '%s\n' "$OUT" | tail -n 1)"
BODY_BYTES="$(printf '%s\n' "$OUT" | sed '$d' | LC_ALL=C wc -c | tr -d ' ')"
assert_eq "cap: exit 0" 0 "$RC"
assert_eq "cap: last line is the truncation record" true "$(printf '%s\n' "$LAST" | "$JQ_DIR/jq" -r '.truncated')"
if ((BODY_BYTES <= 65536 && BODY_BYTES > 60000)); then pass "cap: rows stop at 64 KB ($BODY_BYTES bytes)"; else fail "cap: rows stop at 64 KB" "$BODY_BYTES bytes"; fi
assert_eq "cap: the second PR is never fetched" 0 "$(grep -c 'pulls/32' "$T/calls.log")"

S="$TEST_TMPDIR/lane-summary"
mkdir -p "$S"
cp "$F/repo.json" "$S/"
printf '%s\n' '{"number":81,"user":{"login":"ann"},"merged_at":"2026-09-01T00:00:00Z"}' >"$S/one-81.json"
printf '[]\n' >"$S/comments-81.json"
cp "$F/threads-12.json" "$S/threads-81.json"
LANE_REVIEW='<summary>Uncovered rules (1)</summary>

claude-lane: claude-review'
NO_BLOCK='No blocking findings.

claude-lane: claude-review'
# shellcheck disable=SC2016 # backticks and jq variables are fixture data, not expansions
LANE_COMMENT='<summary>Uncovered rules (1)</summary>

`claude-lane: claude-security-review`
'
# shellcheck disable=SC2016 # backticks and jq variables are fixture data, not expansions
"$JQ_DIR/jq" -n --arg lane "$LANE_REVIEW" --arg plain "$NO_BLOCK" '[
  {user: {login: "github-actions[bot]", id: 41898282, type: "Bot"}, body: $lane},
  {user: {login: "github-actions[bot]", id: 41898282, type: "Bot"}, body: $plain},
  {user: {login: "github-actions[bot]", id: 41898282, type: "Bot"}, body: "<summary>Uncovered rules (1)</summary> with no footer"},
  {user: {login: "other-ci[bot]", id: 5, type: "Bot"}, body: $lane},
  {user: {login: "github-actions[bot]", id: 7, type: "Bot"}, body: $lane}
]' >"$S/reviews-81.json"
# shellcheck disable=SC2016 # backticks and jq variables are fixture data, not expansions
"$JQ_DIR/jq" -n --arg lane "$LANE_COMMENT" --arg mid "<summary>Uncovered rules (1)</summary>
claude-lane: claude-review
then more text" '[
  {user: {login: "github-actions[bot]", id: 41898282, type: "Bot"}, body: $lane},
  {user: {login: "github-actions[bot]", id: 41898282, type: "Bot"}, body: $mid},
  {user: {login: "carol", id: 9, type: "User"}, author_association: "MEMBER", body: $lane}
]' >"$S/issue-comments-81.json"
run "$S" --pr 81 --repo o/r
assert_eq "lane summary: exit 0" 0 "$RC"
# shellcheck disable=SC2016 # backticks and jq variables are fixture data, not expansions
assert_eq "lane summary: only the lane bot's footed review body and PR comment that hold an Uncovered rules block" \
  '[{"pr":81,"source":"lane-summary","author":"github-actions[bot]","kind":"review","path":null,"line":null,"body":"<summary>Uncovered rules (1)</summary>\n\nclaude-lane: claude-review"},{"pr":81,"source":"lane-summary","author":"github-actions[bot]","kind":"comment","path":null,"line":null,"body":"<summary>Uncovered rules (1)</summary>\n\n`claude-lane: claude-security-review`\n"}]' \
  "$(q '.')"
touch "$S/fail-issue-comments-81"
run "$S" --pr 81 --repo o/r
assert_eq "lane summary: a failed PR comments read exits 2 with empty stdout" "2:" "$RC:$OUT"

if ((FAILED > 0)); then
  printf '%d of %d checks failed\n' "$FAILED" "$CASE_NUM" >&2
  exit 1
fi
printf 'all %d checks passed\n' "$CASE_NUM"
