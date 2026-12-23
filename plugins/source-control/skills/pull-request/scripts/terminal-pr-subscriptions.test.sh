#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/terminal-pr-subscriptions.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

PLUGIN_ROOT="$SCRIPT_DIR"
until [[ -d "$PLUGIN_ROOT/.claude-plugin" || "$PLUGIN_ROOT" == / ]]; do
  PLUGIN_ROOT="$(dirname "$PLUGIN_ROOT")"
done
# shellcheck source=/dev/null
source "$PLUGIN_ROOT/scripts/test-helpers.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not installed"

LIST="$SCRIPT_DIR/fixtures/gh-event-subscription-list.json"
STATES="$SCRIPT_DIR/fixtures/gh-graphql-pull-request-states.json"
PARTIAL="$SCRIPT_DIR/fixtures/gh-graphql-partial-errors.json"
STUB_DIR="$TEST_TMPDIR/stubs"
CALLS="$TEST_TMPDIR/calls"
export CALLS STATES
mkdir -p "$STUB_DIR"
cat >"$STUB_DIR/gh" <<'STUB_EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$CALLS"
case "$1 $2" in
"event subscription") cat "$STUB_LIST" ;;
"api graphql")
  if [[ "$STUB_STATES" == every-pr-merged ]]; then
    grep -oE 's[0-9]+: ' <<<"$4" | jq -Rnc --slurpfile states "$STATES" \
      '{data: ([inputs | {(rtrimstr(": ")): $states[0].data.s0}] | add)}'
    exit 0
  fi
  cat "$STUB_STATES"
  exit "$STUB_STATES_RC"
  ;;
*) exit 99 ;;
esac
STUB_EOF
chmod +x "$STUB_DIR/gh"

run() {
  local list_answer="$1" states_answer="$2" states_rc="${3:-0}"
  local script_args=("${@:4}")
  : >"$CALLS"
  OUT=$(PATH="${PATH_PREFIX:+$PATH_PREFIX:}$STUB_DIR:$PATH" STUB_LIST="$list_answer" STUB_STATES="$states_answer" \
    STUB_STATES_RC="$states_rc" bash "$SCRIPT" ${script_args[@]+"${script_args[@]}"} 2>/dev/null)
  RC=$?
}
edit() {
  local edited_copy="$1" captured_answer="$2" jq_program="$3"
  jq -c "$jq_program" "$captured_answer" >"$TEST_TMPDIR/$edited_copy"
}
sub() { printf "sub_%s" "$(printf "$1%.0s" $(seq $((64 / ${#1}))))"; }

PRS=https://github.com/melodic-software/claude-code-plugins/pull
MERGED_AND_CLOSED="$(sub 2)
$(sub 1a)
$(sub 1b)
$(sub 1c)
$(sub 0)"

run "$LIST" "$STATES"
assert_exit "captured answers: exits 0" 0 "$RC"
assert_eq "captured answers: prints every subscription of the merged and closed PRs, and not the open PR's" \
  "$MERGED_AND_CLOSED" "$OUT"
assert_eq "captured answers: two reads, one listing past gh's default of 30 and one reading each PR's state once" \
  "event subscription list --limit 1000 --json id,resourceUrl
api graphql -f query=query { s0: resource(url: \"https://github.com/melodic-software/ci-workflows/pull/1447\") { ... on PullRequest { state } } s1: resource(url: \"$PRS/21783\") { ... on PullRequest { state } } s2: resource(url: \"$PRS/21831\") { ... on PullRequest { state } } s3: resource(url: \"$PRS/21973\") { ... on PullRequest { state } } }" \
  "$(cat "$CALLS")"

edit unread "$STATES" '.data.s0 = null'
run "$LIST" "$TEST_TMPDIR/unread"
assert_exit "a PR that reads null (no access): exits 0" 0 "$RC"
assert_eq "a PR that reads null (no access): its subscription is not printed" "${MERGED_AND_CLOSED%$'\n'*}" "$OUT"

run "$LIST" "$PARTIAL" 1
assert_exit "errors beside the data: exits 0" 0 "$RC"
assert_eq "errors beside the data: the state that read still counts" "$(sub 0)" "$OUT"

edit no-data "$PARTIAL" '.data = null'
run "$LIST" "$TEST_TMPDIR/no-data" 1
assert_exit "errors and no data: exits 1" 1 "$RC"
assert_silent "errors and no data: prints nothing" "$OUT"

run "$LIST" /dev/null 1
assert_exit "a state read with no answer: exits 1" 1 "$RC"
assert_silent "a state read with no answer: prints nothing" "$OUT"

run "$TEST_TMPDIR/absent" "$STATES"
assert_exit "a failed list read: exits 1" 1 "$RC"
assert_silent "a failed list read: prints nothing" "$OUT"

edit other-resources "$LIST" '.[0].resourceUrl |= sub("/pull/"; "/issues/") | .[1].resourceUrl += "/files"
  | .[2].resourceUrl |= sub("github.com"; "ghe.example.com") | .[3].resourceUrl += "\") { id } x: resource(url: \"" | .[:4]'
run "$TEST_TMPDIR/other-resources" every-pr-merged
assert_exit "resources that are not github.com pull requests: exits 0" 0 "$RC"
assert_silent "resources that are not github.com pull requests: prints nothing" "$OUT"
assert_not_contains "resources that are not github.com pull requests: none reaches a query" "$(cat "$CALLS")" graphql

edit odd-ids "$LIST" '.[0].id = "-h" | .[2].id = "sub_1;x" | .[3].id = "sub 1"'
run "$TEST_TMPDIR/odd-ids" "$STATES"
assert_eq "an ID that is not one plain word is not printed" "$(sub 1c)
$(sub 0)" "$OUT"

edit many "$LIST" '[range(1; 106) | {id: "sub_\(.)", resourceUrl: "https://github.com/acme/app/pull/\(.)"}]'
run "$TEST_TMPDIR/many" every-pr-merged
assert_eq "105 PRs: prints all 105, in list order" "$(jq -r '.[].id' "$TEST_TMPDIR/many")" "$OUT"
assert_eq "105 PRs: reads their states in two queries" 2 "$(grep -c '^api graphql' "$CALLS")"

mkdir -p "$TEST_TMPDIR/crlf"
# shellcheck disable=SC2016 # the wrapper expands these
printf '#!/usr/bin/env bash\n"%s" "$@" | sed "s/$/\\r/"\nexit "${PIPESTATUS[0]}"\n' "$(command -v jq)" >"$TEST_TMPDIR/crlf/jq"
chmod +x "$TEST_TMPDIR/crlf/jq"
PATH_PREFIX="$TEST_TMPDIR/crlf" run "$LIST" "$STATES"
assert_eq "jq writing CRLF lines (Windows): prints the same IDs" "$MERGED_AND_CLOSED" "$OUT"
assert_not_contains "jq writing CRLF lines (Windows): no carriage return reaches the query" "$(cat "$CALLS")" $'\r'

run "$LIST" "$STATES" 0 --help
assert_exit "--help: exits 0" 0 "$RC"
assert_contains "--help: prints the usage" "$OUT" "MERGED or CLOSED"
run "$LIST" "$STATES" 0 --repo acme/app
assert_exit "an unknown argument: exits 2" 2 "$RC"

[[ ${FAILED:-1} -eq 0 ]] || exit 1
exit 0
