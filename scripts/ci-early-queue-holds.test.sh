#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml .github/workflows/_pr-select-tests.yml .github/scripts/pr-require-checks/check-early-queue-holds.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/pr-require-checks.yml"
SELECT_WORKFLOW="$ROOT/.github/workflows/_pr-select-tests.yml"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=lib/ci-step.sh
. "$ROOT/scripts/lib/ci-step.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

NAME='Fail a queued pull request a hold stops, before the lanes'
step="$(ci_step::read "$SELECT_WORKFLOW" "$NAME" "$TMP_ROOT/body.sh")" || ci_step::abort "$SELECT_WORKFLOW" "$NAME"
if [[ "$step" == *"if: github.event_name == 'merge_group'"* && "$step" != *"continue-on-error"* ]]; then
  ok "step runs only in the merge queue and fails the job on its exit code"
else
  fail "step lost its merge_group condition or continues on error"
fi
order="$(grep -nE "^  select-tests:$|^      - name: ($NAME|Fetch base)$" "$SELECT_WORKFLOW" | cut -d: -f1 | head -3 | paste -sd' ')"
read -r job_line hold_line fetch_line <<<"$order"
if [[ -n "${fetch_line:-}" && "$job_line" -lt "$hold_line" && "$hold_line" -lt "$fetch_line" ]]; then
  ok "step sits in select-tests before the history fetch"
else
  fail "step is not in select-tests before the history fetch (lines: $order)"
fi
if grep -qE "^      - (select-tests|mark-lanes)$" <<<"$(awk '/^  ci-status:$/ { on = 1 } on && /^    if:/ { exit } on' "$WORKFLOW")"; then
  ok "ci-status still needs select-tests, so a held group's aggregate fails"
else
  fail "ci-status no longer needs select-tests"
fi

RULES="$TMP_ROOT/rules"
mkdir -p "$RULES"
cp "$ROOT/.github/scripts/pr-merge/merge-holds.mjs" "$ROOT/.github/actions/log-api-budget/api-budget.bash" "$RULES/"

mkdir -p "$TMP_ROOT/bin"
cat >"$TMP_ROOT/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB_LOG"
[[ -z "${GH_DEBUG:-}" ]] || echo "* Request to https://api.github.com/x" >&2
case "$*" in
"api graphql "*)
  [[ "${STUB_FAIL:-}" != graphql ]] || exit 1
  printf '%s\n' "${STUB_EDITED:-}"
  ;;
*/issues/*/comments*)
  [[ "${STUB_FAIL:-}" != comments ]] || exit 1
  printf '%s\n' "${STUB_COMMENTS:-[]}" | jq -c '.[]'
  ;;
*/reviews*)
  [[ "${STUB_FAIL:-}" != reviews ]] || exit 1
  printf '%s\n' "${STUB_REVIEWS:-[]}" | jq -c '.[]'
  ;;
*/pulls/*)
  [[ "${STUB_FAIL:-}" != pulls ]] || exit 1
  [[ "$2" != -i ]] || printf 'HTTP/2.0 200 OK\r\nX-Ratelimit-Remaining: 4000\r\nX-Ratelimit-Resource: core\r\n\r\n'
  printf '%s\n' "$STUB_PULL"
  ;;
*/statuses*)
  [[ "${STUB_FAIL:-}" != statuses ]] || exit 1
  [[ "$2" != -i ]] || printf 'HTTP/2.0 200 OK\r\nX-Ratelimit-Remaining: 3999\r\nX-Ratelimit-Resource: core\r\n\r\n'
  printf '%s\n' "${STUB_STATUSES:-[]}"
  ;;
*) exit 1 ;;
esac
EOF
chmod +x "$TMP_ROOT/bin/gh"

HEAD=fedcba9876543210fedcba9876543210fedcba98
GROUP_BASE=89abcdef0123456789abcdef0123456789abcdef
REF="refs/heads/gh-readonly-queue/main/pr-7-$GROUP_BASE"
LANE='{"login":"github-actions[bot]"}'
PERSON='{"id":5,"type":"User"}'
pull() { jq -cn --arg h "$HEAD" --argjson l "${1:-[]}" --argjson u "${2:-$PERSON}" '{number: 7, head: {sha: $h}, labels: $l, user: $u}'; }
status() { jq -cn --arg c "$1" --arg s "$2" --argjson u "$LANE" '{context: $c, state: $s, creator: $u, description: "The lane stopped"}'; }

expect() {
  local label="$1" want_rc="$2" out rc
  : >"$TMP_ROOT/log"
  rm -rf "$TMP_ROOT/api-budget"
  out="$(cd "$ROOT" && PATH="$TMP_ROOT/bin:$PATH" STUB_LOG="$TMP_ROOT/log" STUB_PULL="$3" STUB_STATUSES="$4" \
    GITHUB_REPOSITORY=o/r GITHUB_REF="${GROUP_REF-$REF}" RULES="${RULES_DIR-$RULES}" RUNNER_TEMP="$TMP_ROOT" \
    LANES_APP_SENDER_ID="${SENDER_ID:-99}" STUB_COMMENTS="${STUB_COMMENTS:-[]}" STUB_REVIEWS="${STUB_REVIEWS:-[]}" STUB_EDITED="${STUB_EDITED:-}" AUTOMATION_LANES_ENABLED="${ENABLED-true}" AUTOMATION_LANES_REPO_ENABLED=true bash -e "$TMP_ROOT/body.sh" 2>&1)" && rc=0 || rc=$?
  if [[ "$rc" -ne "$want_rc" ]]; then
    fail "$label: expected rc=$want_rc got rc=$rc out='$out'"
  elif [[ -n "${5:-}" && "$out" != *"$5"* ]]; then
    fail "$label: output lacks '$5': '$out'"
  elif [[ -n "${6:-}" && "$out" == *"$6"* ]]; then
    fail "$label: output has '$6': '$out'"
  else
    ok "$label"
  fi
}

expect "an unheld pull request passes" 0 "$(pull)" "[$(status pr-unblock/fix-ci success)]" \
  "#7: no hold label, kill switch or lanes App pin holds it before the lanes." "::error::"
if [[ "$(cat "$TMP_ROOT/log")" == "api -i repos/o/r/pulls/7"$'\n'"api -i repos/o/r/commits/$HEAD/statuses?per_page=100"$'\n'"api repos/o/r/issues/7/comments?per_page=100 --paginate --jq .[] | @json"$'\n'"api repos/o/r/pulls/7/reviews?per_page=100 --paginate --jq .[] | @json" ]]; then
  ok "it reads #7, its head's statuses, its comments and its reviews, once each"
else
  fail "unexpected reads: '$(cat "$TMP_ROOT/log")'"
fi
if [[ "$(jq -r '.[0].context' "$TMP_ROOT/queued-head-statuses.json" 2>&1)" == pr-unblock/fix-ci ]]; then
  ok "the head's statuses are kept for the merge-group scope step"
else
  fail "queued-head-statuses.json does not hold the statuses read: '$(cat "$TMP_ROOT/queued-head-statuses.json" 2>&1)'"
fi
expect "the step ends with its api-calls notice: the pull, the statuses, the comments and the reviews" 0 "$(pull)" "[]" \
  "::notice title=api-calls::github-token=4 not-modified=0"
STUB_FAIL=statuses expect "an unreadable statuses page leaves the holds judged" 1 "$(pull '[{"name":"do-not-merge"}]')" "[]" \
  "::error::#7 carries the 'do-not-merge' label"
if [[ ! -e "$TMP_ROOT/queued-head-statuses.json" ]]; then
  ok "an unreadable statuses page leaves no statuses file"
else
  fail "a failed statuses read left '$(cat "$TMP_ROOT/queued-head-statuses.json")'"
fi
expect "do-not-merge fails before the lanes" 1 "$(pull '[{"name":"do-not-merge"}]')" "[]" \
  "::error::#7 carries the 'do-not-merge' label; the merge queue removes it. Remove the label and re-queue to merge. The lanes do not run"
expect "needs-human fails before the lanes" 1 "$(pull '[{"name":"needs-human"}]')" "[]" "::error::#7 carries 'needs-human'"
expect "pr-verify-failed fails before the lanes" 1 "$(pull '[{"name":"pr-verify-failed"}]')" "[]" "::error::#7 carries 'pr-verify-failed'"
expect "an unheld label passes" 0 "$(pull '[{"name":"bug"}]')" "[]"
echo '{"config":{"role_labels":{"human-gated":"hitl"}}}' >"$RULES/tracker.json"
expect "the base tracker's human-gated label holds" 1 "$(pull '[{"name":"hitl"}]')" "[]" "::error::#7 carries 'hitl'"
expect "with the tracker's own label, needs-human is not a hold" 0 "$(pull '[{"name":"needs-human"}]')" "[]"
echo '{"config":{"role_labels":{"human-gated":" "}}}' >"$RULES/tracker.json"
expect "a tracker label that is no label holds before the lanes, naming the setting" 1 "$(pull)" "[]" \
  "::error::#7 is held: docs/conventions/work-items.yaml: tracker.config.role_labels.human-gated is not a label."
rm "$RULES/tracker.json"
expect "a pr-unblock stop on the head does not hold" 0 "$(pull)" "[$(status pr-unblock/fix-ci failure)]"
ENABLED=false expect "the lanes App's pull request fails while the kill switch is on" 1 "$(pull '[]' '{"id":99,"type":"Bot"}')" "[]" \
  "::error::#7: the lanes kill switch is on"
ENABLED=false expect "a person's pull request is not held by the kill switch" 0 "$(pull)" "[]"
ENABLED=true expect "the lanes App's pull request passes with the switch off" 0 "$(pull '[]' '{"id":99,"type":"Bot"}')" "[]"
ENABLED=false
expect "every hold is named, and a pr-unblock stop is none" 1 "$(pull '[{"name":"do-not-merge"}]' '{"id":99,"type":"Bot"}')" "[$(status pr-unblock/conflict error)]" \
  "the lanes kill switch is on" "'pr-unblock/conflict' is error"
n=$(grep -c "^::error::" <<<"$(cd "$ROOT" && PATH="$TMP_ROOT/bin:$PATH" STUB_LOG="$TMP_ROOT/log" STUB_PULL="$(pull '[{"name":"do-not-merge"}]' '{"id":99,"type":"Bot"}')" \
STUB_STATUSES="[$(status pr-unblock/conflict error)]" GITHUB_REPOSITORY=o/r GITHUB_REF="$REF" RULES="$RULES" RUNNER_TEMP="$TMP_ROOT" \
LANES_APP_SENDER_ID=99 AUTOMATION_LANES_ENABLED=false AUTOMATION_LANES_REPO_ENABLED=true bash -e "$TMP_ROOT/body.sh" 2>&1)")
if [[ "$n" -eq 2 ]]; then ok "two holds give two errors"; else fail "two holds gave $n errors"; fi
unset ENABLED

FIXTURE="$ROOT/.github/scripts/pr-merge/fixtures/queued-pin-hold.json"
PIN_REF="refs/heads/gh-readonly-queue/main/pr-19855-$GROUP_BASE"
PIN_PULL="$(jq -c '.person.pull' "$FIXTURE")"
PIN_TEXT="::error::#19855: its head is not e83b6b7873b64072614f5c8d2bdc03f96ef33bd6, the head the lanes App pinned when it armed auto-merge"
pin_expect() {
  STUB_COMMENTS="$(jq -c '.person.comments' "$FIXTURE")" STUB_REVIEWS="${PIN_REVIEWS:-$(jq -c '.person.reviews' "$FIXTURE")}" \
  STUB_EDITED="$(jq -c '.person.edited' "$FIXTURE")" GROUP_REF="$PIN_REF" expect "$@"
}
SENDER_ID="$(jq -r '.appId' "$FIXTURE")"
SENDER_ID="$SENDER_ID" pin_expect "with merge.pin-hold absent at the base, a pin naming another head holds nothing and says so" 0 "$PIN_PULL" "[]" \
  "#19855: pin holds are off (merge.pin-hold), so nothing holds it for this: its head is not e83b6b78" "::error::"
echo false >"$RULES/pin-hold"
SENDER_ID="$SENDER_ID" pin_expect "with merge.pin-hold false at the base, the pin holds nothing" 0 "$PIN_PULL" "[]" \
  "pin holds are off (merge.pin-hold)" "::error::"
echo true >"$RULES/pin-hold"
SENDER_ID="$SENDER_ID" pin_expect "a lanes App pin naming another head fails before the lanes, with ci-status's text" 1 "$PIN_PULL" "[]" \
  "$PIN_TEXT"
if grep -qxF "api graphql -f query=query(\$id: ID!) { node(id: \$id) { ... on IssueComment { lastEditedAt } } } -f id=IC_kwDOTCGFQM8AAAABr9_sGQ" "$TMP_ROOT/log"; then
  ok "it reads the pin's edit time by its node id"
else
  fail "no edit-time read of the pin: '$(cat "$TMP_ROOT/log")'"
fi
SENDER_ID="$SENDER_ID" STUB_FAIL=graphql pin_expect "an unread pin edit time leaves the pin to ci-status" 0 "$PIN_PULL" "[]" \
  "no hold label, kill switch or lanes App pin holds it" "::error::"
SENDER_ID="$SENDER_ID" STUB_FAIL=comments pin_expect "unread comments leave the pin to ci-status" 0 "$PIN_PULL" "[]" \
  "::notice::the comments or reviews of #19855 did not read; ci-status judges its lanes App pin." "::error::"
SENDER_ID="$SENDER_ID" STUB_FAIL=reviews pin_expect "unread reviews leave the pin to ci-status, and the labels are still judged" 1 \
  "$(jq -c '.labels += [{name: "do-not-merge"}]' <<<"$PIN_PULL")" "[]" "::error::#19855 carries the 'do-not-merge' label" "its head is not"
APPROVED_PULL="$(jq -c '.approval.commit_id as $h | .person.pull | .head.sha = $h' "$FIXTURE")"
SENDER_ID="$SENDER_ID" PIN_REVIEWS="$(jq -c '.person.reviews + [.approval]' "$FIXTURE")" pin_expect "a person's approval of the queued head leaves the pin to ci-status" 0 \
  "$APPROVED_PULL" "[]" "no hold label, kill switch or lanes App pin holds it" "::error::"
SENDER_ID="$SENDER_ID" pin_expect "without the approval, that head holds" 1 "$APPROVED_PULL" "[]" "its head is not e83b6b78"
rm "$RULES/pin-hold"
mkdir -p "$TMP_ROOT/prior"
cp "$RULES/api-budget.bash" "$TMP_ROOT/prior/"
echo "export { queueHolds } from \"$RULES/merge-holds.mjs\";" >"$TMP_ROOT/prior/merge-holds.mjs"
SENDER_ID="$SENDER_ID" RULES_DIR="$TMP_ROOT/prior" pin_expect "a base module without queuedPinHold leaves the pin to ci-status" 0 "$PIN_PULL" "[]" \
  "no hold label, kill switch or lanes App pin holds it" "::error::"

STUB_FAIL=pulls expect "an unreadable pull request passes to ci-status" 0 "$(pull '[{"name":"do-not-merge"}]')" "[]" \
  "::warning::could not read #7; ci-status judges the holds."
expect "a pull request with no head passes to ci-status" 0 '{"number":7,"head":{},"labels":[{"name":"do-not-merge"}]}' "[]" \
  "::warning::the head of #7 is not a commit SHA"
GROUP_REF=refs/heads/gh-readonly-queue/main/pr-7-abc expect "an unparsable ref passes to ci-status" 0 "$(pull)" "[]" \
  "::warning::cannot read a pull request number from the merge-group ref"
if [[ -s "$TMP_ROOT/log" ]]; then fail "an unparsable ref was read: '$(cat "$TMP_ROOT/log")'"; else ok "an unparsable ref makes no call"; fi
RULES_DIR='' expect "no base rules pass to ci-status" 0 "$(pull '[{"name":"do-not-merge"}]')" "[]" \
  "::notice::the base commit's hold rules did not read; ci-status judges the holds."
if [[ -s "$TMP_ROOT/log" ]]; then fail "no base rules still read: '$(cat "$TMP_ROOT/log")'"; else ok "no base rules make no call"; fi
mkdir -p "$TMP_ROOT/old"
cp "$RULES/api-budget.bash" "$TMP_ROOT/old/"
echo 'export const unblockStops = () => [];' >"$TMP_ROOT/old/merge-holds.mjs"
RULES_DIR="$TMP_ROOT/old" expect "a base module without queueHolds passes to ci-status" 0 "$(pull '[{"name":"do-not-merge"}]')" "[]" \
  "::warning::the base commit's merge-holds.mjs could not judge #7; ci-status judges the holds."

test_harness::report
