#!/usr/bin/env bash
# shellcheck disable=SC2016  # backticks and $STUB are literal text here
set -euo pipefail
unset RUNNER_TEMP
unset GITHUB_RUN_ID GITHUB_WORKFLOW_REF

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/report-escalation.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

HEAD_A=1111111111111111111111111111111111111111
HEAD_B=2222222222222222222222222222222222222222
MARKER='<!-- work-items:escalation lane=pr-unblock kind=escalated -->'
FAILED=0

ok() { printf 'ok - %s\n' "$1"; }
not_ok() {
  printf 'not ok - %s\n' "$1"
  FAILED=1
}
check() {
  if [[ $2 == "$3" ]]; then ok "$1"; else not_ok "$1: expected [$2], got [$3]"; fi
}
has() {
  if grep -qF -- "$2" "$3"; then ok "$1"; else not_ok "$1: [$2] not in $3"; fi
}

mkdir -p "$TMP/bin"
cat >"$TMP/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB/calls"
method=GET endpoint=''
args=("$@")
for ((i = 0; i < ${#args[@]}; i++)); do
  case ${args[i]} in
  -X) method=${args[i + 1]} ;;
  repos/* | graphql) endpoint=${args[i]} ;;
  body=@*)
    cat "${args[i]#body=@}" >>"$STUB/bodies"
    printf '\n=====\n' >>"$STUB/bodies"
    ;;
  esac
done
printf '%s %s\n' "$method" "$endpoint" >>"$STUB/requests"
# The api-budget wrapper asks for the headers (-i): a status line and one
# rate-limit header lead the body.
[[ " $* " != *" -i "* ]] || printf 'HTTP/2.0 201 Created\r\nx-ratelimit-remaining: 4999\r\n\r\n'
# The merge-queue entry read and the dequeue (leave_queue): queued holds the
# entry, fail_dequeue refuses the dequeue.
if [[ $endpoint == graphql && " $* " == *mergeQueueEntry* ]]; then
  echo queue-read >>"$STUB/queue"
  entry=null
  [[ -f $STUB/queued ]] && entry='{"id":"MQE_1"}'
  printf '{"data":{"repository":{"pullRequest":{"id":"PR_42","mergeQueueEntry":%s}}}}\n' "$entry"
  exit 0
fi
if [[ $endpoint == graphql && " $* " == *dequeuePullRequest* ]]; then
  echo "dequeue $*" >>"$STUB/queue"
  [[ -f $STUB/fail_dequeue ]] && { echo 'stub gh: dequeue failed' >&2; exit 1; }
  echo '{"data":{"dequeuePullRequest":{"clientMutationId":null}}}'
  exit 0
fi
case "$method $endpoint" in
"GET repos/o/r/issues/42") cat "$STUB/issue.json" ;;
"GET repos/o/r/issues/42/comments?per_page=100") cat "$STUB/comments.json" ;;
"GET graphql")
  [[ -f $STUB/fail_graphql ]] && { echo 'stub gh: graphql failed' >&2; exit 1; }
  # threads.json holds an array of pages; each graphql call serves the next.
  n=$(cat "$STUB/graphql_n" 2>/dev/null || echo 0)
  echo $((n + 1)) >"$STUB/graphql_n"
  if [[ -f $STUB/threads.json ]]; then
    jq -e ".[$n]" "$STUB/threads.json" || { echo "stub gh: no page $n" >&2; exit 1; }
  else
    echo '{"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}}}'
  fi
  ;;
"POST repos/o/r/issues/42/labels")
  [[ -f $STUB/fail_labels ]] && { echo 'stub gh: label POST failed' >&2; exit 1; }
  echo '{}'
  ;;
"POST repos/o/r/issues/42/comments")
  # fail_comments holds how many more comment POSTs fail.
  left=$(cat "$STUB/fail_comments" 2>/dev/null || echo 0)
  if ((left > 0)); then
    echo $((left - 1)) >"$STUB/fail_comments"
    echo 'stub gh: comment POST failed' >&2
    exit 1
  fi
  echo '{}'
  ;;
"PATCH repos/o/r/issues/comments/"*)
  echo '{}'
  ;;
"GET repos/o/r/commits/"*"/statuses?per_page=100")
  if [[ -f $STUB/fail_statuses ]]; then
    echo '{"message":"API rate limit exceeded","status":"403"}'
    printf 'gh: API rate limit exceeded (HTTP 403)\n100%% used\n' >&2
    exit 1
  fi
  cat "$STUB/statuses.json" 2>/dev/null || echo '[]'
  ;;
"POST repos/o/r/statuses/"*)
  [[ -f $STUB/fail_status ]] && { echo 'stub gh: status POST failed' >&2; exit 1; }
  echo '{}'
  ;;
# This run's jobs and a job's annotations (status mode, feedback-publish-failed).
"GET repos/o/r/actions/runs/777/jobs?filter=latest&per_page=100")
  [[ -f $STUB/fail_jobs ]] && { echo 'stub gh: HTTP 502' >&2; exit 1; }
  cat "$STUB/jobs.json"
  ;;
"GET repos/o/r/check-runs/"*"/annotations?per_page=100")
  id=${endpoint#repos/o/r/check-runs/}
  cat "$STUB/annotations-${id%%/*}.json"
  ;;
"GET repos/o/r/commits/"*"/check-runs?check_name=pr-unblock%20%2F%20address-feedback&per_page=100")
  cat "$STUB/rounds.json" 2>/dev/null || echo '{"check_runs":[]}'
  ;;
"GET repos/o/r/commits/"*"/check-runs?check_name=pr-unblock-address-feedback%20%2F%20address-feedback&per_page=100")
  cat "$STUB/rounds-new.json" 2>/dev/null || echo '{"check_runs":[]}'
  ;;
*) echo "stub gh: unexpected $method $endpoint" >&2; exit 1 ;;
esac
EOF
printf '#!/usr/bin/env bash\necho git >>"$STUB/calls"\nexit 1\n' >"$TMP/bin/git"
printf '#!/usr/bin/env bash\necho "sleep $1" >>"$STUB/sleeps"\n' >"$TMP/bin/sleep"
chmod +x "$TMP/bin/gh" "$TMP/bin/git" "$TMP/bin/sleep"

setup() {
  STUB="$(mktemp -d "$TMP/case.XXXXXX")"
  mkdir -p "$STUB/ws/.base/docs/conventions"
  printf '{"number":42,"labels":%s}' "$1" >"$STUB/issue.json"
  printf '%s' "$2" >"$STUB/comments.json"
  : >"$STUB/calls"
  : >"$STUB/requests"
  : >"$STUB/bodies"
  : >"$STUB/github_output"
  if [[ ${3:-none} != none ]]; then
    printf 'tracker: %s\n' "$3" >"$STUB/ws/.base/docs/conventions/work-items.yaml"
  fi
}
run() {
  set +e
  (cd "$STUB/ws" && env PATH="$TMP/bin:$PATH" STUB="$STUB" GH_TOKEN=t \
    GITHUB_REPOSITORY=o/r LANES_BOT_LOGIN="${LBL:-}" PR_NUMBER=42 HEAD_SHA="${2:-$HEAD_A}" \
    TARGET_URL="${TARGET_URL:-}" GITHUB_OUTPUT="$STUB/github_output" ESCALATION_REASON="$1" "$SUT" ${MODE:+"$MODE"}) >"$STUB/out" 2>&1
  RC=$?
  set -e
}
writes() { grep -cE '^(POST|PATCH)' "$STUB/requests" || true; }
first_body() { sed '/^=====$/q' "$STUB/bodies" | grep -v '^=====$'; }
visible() { first_body | sed '/^<details>$/,$d' | grep -v '^<!-- .* -->$'; }
collapsed() { first_body | sed -n '/^<details>$/,/^<\/details>$/p'; }
within_limits() {
  local lines chars
  lines=$(visible | wc -l)
  chars=$(visible | wc -c)
  if ((lines <= 15 && chars <= 1500)); then echo yes; else echo "no: $lines lines, $chars characters"; fi
}
why_of() { jq -r --arg r "$1" '.[$r].why' "$ROUTES"; }
comment() { printf '[{"id":%s,"body":%s,"user":{"login":"%s","type":"%s"}}]' "${4:-1}" "$(jq -Rs . <<<"$1")" "$2" "$3"; }
bot_marker() { comment "$MARKER"$'\n'"<!-- pr-unblock resume-key=$1 -->"$'\nbody\n\n- Reason: `'"${2:-feedback-question-design}"'`' 'melodic-automation-lanes[bot]' Bot; }
activity_of() {
  case $1 in
    feedback-*) echo address-feedback ;;
    dependency-*) echo review-dependency ;;
    ci-fix-*) echo fix-ci ;;
    shared-copy-*) echo sync-shared-copies ;;
    test-scope-*) echo fix-test-scope ;;
    *) echo resolve-conflicts ;;
  esac
}
context_of() {
  local activity
  activity=$(activity_of "$1")
  if [[ $activity == resolve-conflicts ]]; then echo pr-unblock/conflict; else echo "pr-unblock/$activity"; fi
}

HOLD_REASONS=(feedback-round-cap-security feedback-uncertain-security feedback-disputed-security
  feedback-question-intent feedback-question-design feedback-question-security
  dependency-security-close dependency-escalate
  dependency-escalate-intent dependency-escalate-design dependency-escalate-security dependency-escalate-cost
  superseded-by-main)
declare -A OWNER_REASONS=([feedback-round-cap-security]=security [feedback-uncertain-security]=security
  [feedback-disputed-security]=security [feedback-question-intent]=intent [feedback-question-design]=design
  [feedback-question-security]=security [dependency-security-close]=security [dependency-escalate]=intent
  [dependency-escalate-intent]=intent [dependency-escalate-design]=design
  [dependency-escalate-security]=security [dependency-escalate-cost]=cost [superseded-by-main]=intent)
SESSION_REASONS=(protected-path-conflict conflict-patch-protected-path
  feedback-protected-path ci-fix-protected-path ci-fix-weaken-required ci-fix-escalated
  dependency-round-cap dependency-fix-not-landed dependency-config-unreadable
  dependency-files-truncated dependency-control-uncited dependency-workflow-unpinned
  dependency-pin-invalid dependency-pin-not-applied dependency-pin-protected-path
  dependency-escalate-none dependency-fix-refused
  shared-copy-tooling-changed shared-copy-path-unregistered shared-copy-unexpected-path-staged
  shared-copy-patch-protected-path shared-copy-merge-conflicted
  feedback-untaken-threads feedback-unadjudicated
  feedback-round-cap feedback-uncertain feedback-disputed)
FAIL_REASONS=(workflow-staged unexpected-path-staged repeat-cap unresolved-conflict conflict-patch-invalid conflict-patch-not-applied
  feedback-not-converging feedback-verifier-open feedback-not-landed feedback-invalid feedback-partial
  feedback-incomplete feedback-stood-open feedback-publish-failed feedback-verdict-unreadable feedback-already-addressed
  dependency-invalid
  ci-fix-round-cap ci-fix-empty ci-fix-invalid ci-fix-not-applied ci-fix-weaken-retry
  shared-copy-workflow-staged shared-copy-patch-invalid shared-copy-patch-not-applied
  test-scope-not-all-gaps test-scope-gaps-remain test-scope-invalid test-scope-not-applied test-scope-protected-path)
ROUTES="$SCRIPT_DIR/escalation-routes.json"
check "the routing table holds exactly these reasons" \
  "$(printf '%s\n' "${HOLD_REASONS[@]}" "${SESSION_REASONS[@]}" "${FAIL_REASONS[@]}" | sort)" "$(jq -r 'keys[]' "$ROUTES" | sort)"
check "the routing table holds these for a person" \
  "$(printf '%s\n' "${HOLD_REASONS[@]}" | sort)" "$(jq -r 'to_entries[] | select(.value.route == "hold") | .key' "$ROUTES" | sort)"
check "the routing table queues these for a session builder, each a fail route" \
  "$(printf '%s\n' "${SESSION_REASONS[@]}" | sort)" "$(jq -r 'to_entries[] | select(.value.route == "fail" and .value.label == "needs-session") | .key' "$ROUTES" | sort)"
check "the routing table names no other label" "" "$(jq -r 'to_entries[] | select(.value | has("label")) | select(.value.route != "fail" or .value.label != "needs-session") | .key' "$ROUTES")"
check "the routing table names these owner reasons, each on a hold route" \
  "$(for r in "${!OWNER_REASONS[@]}"; do printf '%s=%s\n' "$r" "${OWNER_REASONS[$r]}"; done | sort)" \
  "$(jq -r 'to_entries[] | select(.value | has("owner-reason")) | select(.value.route == "hold") | "\(.key)=\(.value."owner-reason")"' "$ROUTES" | sort)"
check "the routing table names no owner reason off a hold route" "" "$(jq -r 'to_entries[] | select(.value | has("owner-reason")) | select(.value.route != "hold") | .key' "$ROUTES")"
check "every hold row names its owner reason" "" "$(jq -r 'to_entries[] | select(.value.route == "hold") | select((.value."owner-reason" // "") | IN("intent", "design", "security", "cost") | not) | .key' "$ROUTES")"
for reason in "${HOLD_REASONS[@]}" "${SESSION_REASONS[@]}" "${FAIL_REASONS[@]}"; do
  check "$reason: the table's activity" "$(activity_of "$reason")" "$(jq -r --arg r "$reason" '.[$r].activity' "$ROUTES")"
done

for reason in '' 'repeat-cap ' REPEAT-CAP 'bogus;x'; do
  setup '[]' '[]'
  run "$reason"
  check "rejects reason [$reason]: exit" 1 "$([[ $RC -ne 0 ]] && echo 1 || echo 0)"
  check "rejects reason [$reason]: no gh call" '' "$(cat "$STUB/calls")"
done

for reason in bogus workflow-files dependency-workflow-held; do
  setup '[]' '[]'
  run "$reason"
  check "$reason, unknown: exit 0" 0 "$RC"
  check "$reason, unknown: writes the label then a comment" \
    $'POST repos/o/r/issues/42/labels\nPOST repos/o/r/issues/42/comments' "$(grep '^POST' "$STUB/requests")"
  has "$reason, unknown: label is needs-human" 'labels[]=needs-human' "$STUB/calls"
  check "$reason, unknown: marker is the first line" "$MARKER" "$(head -n 1 "$STUB/bodies")"
  has "$reason, unknown: comment names the lane code" "- Lane code: \`$reason\`" "$STUB/bodies"
  has "$reason, unknown: comment says the table does not list it" 'its routing table does not list' "$STUB/bodies"
  check "$reason, unknown: no activity to dispatch" 0 "$(grep -c 'gh workflow run' "$STUB/bodies" || true)"
  check "$reason, unknown: the heading names the lane and activity" '### pr-unblock / report-escalation' "$(visible | sed -n 1p)"
  check "$reason, unknown: the verdict line follows the heading" \
    'Held for a person: the lane stopped on a reason its routing table does not list, so a person decides.' "$(visible | sed -n 2p)"
  check "$reason, unknown: within 15 visible lines and 1,500 characters" yes "$(within_limits)"
  setup '[]' '[]'
  MODE=status run "$reason"
  check "$reason, unknown, status mode: exit 0" 0 "$RC"
  check "$reason, unknown, status mode: no write" 0 "$(writes)"
done

for reason in "${SESSION_REASONS[@]}"; do
  setup '[]' '[]'
  run "$reason"
  want=$(activity_of "$reason")
  check "$reason, session: exit 0" 0 "$RC"
  check "$reason, session: the needs-session label, then one comment" \
    $'POST repos/o/r/issues/42/labels\nPOST repos/o/r/issues/42/comments' "$(grep -E '^(POST|PATCH)' "$STUB/requests")"
  has "$reason, session: label is needs-session" 'labels[]=needs-session' "$STUB/calls"
  check "$reason, session: never needs-human" 0 "$(grep -c 'needs-human' "$STUB/bodies" "$STUB/calls" | awk -F: '{s+=$2} END {print s}')"
  check "$reason, session: marker is the first line" "<!-- pr-unblock:lane-stopped activity=$want -->" "$(head -n 1 "$STUB/bodies")"
  has "$reason, session: comment names the queue" 'labels it `needs-session` for a session builder' "$STUB/bodies"
  has "$reason, session: names the failing status" "failing \`$(context_of "$reason")\` status" "$STUB/bodies"
  has "$reason, session: gives the dispatch" "gh workflow run pr-unblock-$want.yml -R o/r -f pr-number=42" "$STUB/bodies"
  setup '[]' '[]'
  MODE=status run "$reason"
  check "$reason, session, status mode: posts the failing status" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests")"
done

setup '[{"name":"needs-session"}]' '[]'
run ci-fix-weaken-required
check "session, already labeled: comment only" 'POST repos/o/r/issues/42/comments' "$(grep -E '^(POST|PATCH)' "$STUB/requests")"

for reason in "${HOLD_REASONS[@]}"; do
  setup '[]' '[]'
  run "$reason"
  check "$reason: exit 0" 0 "$RC"
  check "$reason: writes the label then a comment" \
    $'POST repos/o/r/issues/42/labels\nPOST repos/o/r/issues/42/comments' \
    "$(grep '^POST' "$STUB/requests")"
  check "$reason: marker is the first line" "$MARKER" "$(head -n 1 "$STUB/bodies")"
  has "$reason: comment names the reason" "$reason" "$STUB/bodies"
  has "$reason: comment carries the resume key" "resume-key=$HEAD_A" "$STUB/bodies"
  has "$reason: comment says to remove the label" 'remove the `needs-human` label' "$STUB/bodies"
  has "$reason: comment says to dispatch pr-unblock" 'pr-unblock' "$STUB/bodies"
  has "$reason: comment names the PR to dispatch" 'pr-number=42' "$STUB/bodies"
  want=$(activity_of "$reason")
  has "$reason: comment names the activity to dispatch" "gh workflow run pr-unblock-$want.yml -R o/r -f pr-number=42" "$STUB/bodies"
  has "$reason: label defaults to needs-human" 'labels[]=needs-human' "$STUB/calls"
  check "$reason: the comment run posts no commit status" 0 "$(grep -c statuses "$STUB/requests" || true)"
done

PARSE='const { parseReason } = await import(process.env.LIB); const b = (await import("node:fs")).readFileSync(0, "utf8"); process.stdout.write(JSON.stringify(parseReason(b)));'
HOLD_PARSE='const { parseHoldReason } = await import(process.env.LIB); const b = (await import("node:fs")).readFileSync(0, "utf8"); process.stdout.write(JSON.stringify(parseHoldReason(b)));'
hold_reason() { LIB="$SCRIPT_DIR/../lib/stop-reason.mjs" node --input-type=module -e "$HOLD_PARSE" <"$STUB/bodies"; }
for reason in "${HOLD_REASONS[@]}"; do
  setup '[]' '[]'
  run "$reason"
  parsed=$(LIB="$SCRIPT_DIR/../lib/stop-reason.mjs" node --input-type=module -e "$PARSE" <"$STUB/bodies")
  code=${OWNER_REASONS[$reason]:-}
  check "$reason: the stop-reason marker names $code" "{\"lane\":\"pr-unblock\",\"reason\":\"$code\"}" "$parsed"
  check "$reason: the needs-human marker names $code" "{\"lane\":\"pr-unblock\",\"reason\":\"$code\"}" "$(hold_reason)"
  has "$reason: the visible line names $code" "Reason: \`$code\`" "$STUB/bodies"
  check "$reason: the lane code has its own label" 1 "$(grep -cFx -- "- Lane code: \`$reason\`" "$STUB/bodies")"
  check "$reason: Reason names only the owner reason" 0 "$(grep -cF -- "Reason: \`$reason\`" "$STUB/bodies" || true)"
  check "$reason: the resume key stays the second line" "<!-- pr-unblock resume-key=$HEAD_A -->" "$(sed -n 2p "$STUB/bodies")"
  check "$reason: the heading names the lane and activity" '### pr-unblock / report-escalation' "$(visible | sed -n 1p)"
  check "$reason: the verdict line follows the heading" "Held for a person: $(why_of "$reason")." "$(visible | sed -n 2p)"
  check "$reason: within 15 visible lines and 1,500 characters" yes "$(within_limits)"
done
setup '[]' '[]'
run bogus
check "an unlisted reason's hold carries no stop-reason marker" null \
  "$(LIB="$SCRIPT_DIR/../lib/stop-reason.mjs" node --input-type=module -e "$PARSE" <"$STUB/bodies")"
check "an unlisted reason's needs-human reads intent, never workflow" '{"lane":"pr-unblock","reason":"intent"}' "$(hold_reason)"
check "an unlisted reason's markers come before the heading" '### pr-unblock / report-escalation' "$(grep -v '^<!--' "$STUB/bodies" | sed -n 1p)"

for reason in "${FAIL_REASONS[@]}"; do
  setup '[]' '[]'
  run "$reason"
  want=$(activity_of "$reason")
  check "$reason, fail: exit 0" 0 "$RC"
  check "$reason, fail: one comment, no label" 'POST repos/o/r/issues/42/comments' "$(grep -E '^(POST|PATCH)' "$STUB/requests")"
  check "$reason, fail: marker is the first line" "<!-- pr-unblock:lane-stopped activity=$want -->" "$(head -n 1 "$STUB/bodies")"
  check "$reason, fail: no escalation marker" 0 "$(grep -c 'work-items:escalation' "$STUB/bodies" || true)"
  has "$reason, fail: names the reason" "- Reason: \`$reason\`" "$STUB/bodies"
  has "$reason, fail: names the head" "- Head: \`$HEAD_A\`" "$STUB/bodies"
  has "$reason, fail: names the failing status" "failing \`$(context_of "$reason")\` status" "$STUB/bodies"
  has "$reason, fail: says a retry or a new head runs again" 'A new commit to the branch starts clean' "$STUB/bodies"
  has "$reason, fail: gives the dispatch" "gh workflow run pr-unblock-$want.yml -R o/r -f pr-number=42" "$STUB/bodies"
  check "$reason, fail: the dispatch passes no activity input, which the activity's own file does not take" 0 "$(grep -c -- '-f activity=' "$STUB/bodies" || true)"
  check "$reason, fail: the heading names the lane and activity" "### pr-unblock / $want" "$(visible | sed -n 1p)"
  check "$reason, fail: the verdict line follows the heading" "Stopped: $(why_of "$reason")." "$(visible | sed -n 2p)"
  shown=$(visible)
  check "$reason, fail: the retry and dispatch sit in the collapsed block" 0 "$(grep -c -e 'starts clean' -e 'gh workflow run' <<<"$shown" || true)"
  check "$reason, fail: the collapsed block closes the comment" '</details>' "$(first_body | grep -v '^$' | tail -n 1)"
  check "$reason, fail: within 15 visible lines and 1,500 characters" yes "$(within_limits)"
  check "$reason, fail: names no label" 0 "$(grep -c 'needs-human' "$STUB/bodies" "$STUB/calls" | awk -F: '{s+=$2} END {print s}')"
  check "$reason, fail: reads no issue labels" 0 "$(grep -c '^GET repos/o/r/issues/42$' "$STUB/requests" || true)"
  check "$reason, fail: no commit status" 0 "$(grep -c statuses "$STUB/requests" || true)"
done

for reason in "${SESSION_REASONS[@]}"; do
  setup '[]' '[]'
  run "$reason"
  want=$(activity_of "$reason")
  check "$reason, session: exit 0" 0 "$RC"
  check "$reason, session: the needs-session label, then one comment" \
    $'POST repos/o/r/issues/42/labels\nPOST repos/o/r/issues/42/comments' "$(grep -E '^(POST|PATCH)' "$STUB/requests")"
  has "$reason, session: label is needs-session" 'labels[]=needs-session' "$STUB/calls"
  check "$reason, session: never needs-human" 0 "$(grep -c 'needs-human' "$STUB/bodies" "$STUB/calls" | awk -F: '{s+=$2} END {print s}')"
  check "$reason, session: marker is the first line" "<!-- pr-unblock:lane-stopped activity=$want -->" "$(head -n 1 "$STUB/bodies")"
  has "$reason, session: comment names the queue" 'labels it `needs-session` for a session builder' "$STUB/bodies"
  has "$reason, session: names the failing status" "failing \`$(context_of "$reason")\` status" "$STUB/bodies"
  has "$reason, session: gives the dispatch" "gh workflow run pr-unblock-$want.yml -R o/r -f pr-number=42" "$STUB/bodies"
  setup '[]' '[]'
  MODE=status run "$reason"
  check "$reason, session, status mode: posts the failing status" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests")"
done

setup '[{"name":"needs-session"}]' '[]'
run ci-fix-escalated
check "session, already labeled: comment only" 'POST repos/o/r/issues/42/comments' "$(grep -E '^(POST|PATCH)' "$STUB/requests")"

setup '[]' '[]'
run ci-fix-escalated
session_body=$(sed '/^=====$/d' "$STUB/bodies")
setup '[]' "$(comment "$session_body" 'melodic-automation-lanes[bot]' Bot 77)"
run ci-fix-escalated
check "session, same head, label removed: exit 0" 0 "$RC"
check "session, same head, label removed: label only" 'POST repos/o/r/issues/42/labels' "$(grep -E '^(POST|PATCH)' "$STUB/requests")"
setup '[{"name":"needs-session"}]' "$(comment "$session_body" 'melodic-automation-lanes[bot]' Bot 77)"
run ci-fix-escalated
check "session, same head, still labeled: no write" 0 "$(writes)"

STOP_MARKER='<!-- pr-unblock:lane-stopped activity=fix-ci -->'
setup '[]' '[]'
run ci-fix-round-cap
fail_body=$(sed '/^=====$/d' "$STUB/bodies")
setup '[]' "$(comment "$fail_body" 'melodic-automation-lanes[bot]' Bot 77)"
run ci-fix-round-cap
check "fail, same head, comment unchanged: exit 0" 0 "$RC"
check "fail, same head, comment unchanged: no write" 0 "$(writes)"

setup '[]' '[]'
run ci-fix-weaken-required
session_body=$(sed '/^=====$/d' "$STUB/bodies")
setup '[]' "$(comment "$session_body" 'melodic-automation-lanes[bot]' Bot 77)"
run ci-fix-weaken-required
check "session, same head, label removed: exit 0" 0 "$RC"
check "session, same head, label removed: label only" 'POST repos/o/r/issues/42/labels' "$(grep -E '^(POST|PATCH)' "$STUB/requests")"
setup '[{"name":"needs-session"}]' "$(comment "$session_body" 'melodic-automation-lanes[bot]' Bot 77)"
run ci-fix-weaken-required
check "session, same head, still labeled: no write" 0 "$(writes)"

setup '[]' "$(comment "$STOP_MARKER"$'\nolder text' 'melodic-automation-lanes[bot]' Bot 77)"
run ci-fix-round-cap "$HEAD_B"
check "fail, new head: edits the comment in place" 'PATCH repos/o/r/issues/comments/77' "$(grep -E '^(POST|PATCH)' "$STUB/requests")"
has "fail, new head: the edit names the new head" "- Head: \`$HEAD_B\`" "$STUB/bodies"

setup '[]' "$(comment "$STOP_MARKER"$'\nolder text' someone User 77)"
run ci-fix-round-cap
check "fail: a marker a user wrote is not the lane's comment" 'POST repos/o/r/issues/42/comments' "$(grep -E '^(POST|PATCH)' "$STUB/requests")"

setup '[]' "$(comment '<!-- pr-unblock:lane-stopped activity=address-feedback -->'$'\nolder' 'melodic-automation-lanes[bot]' Bot 77)"
run ci-fix-round-cap
check "fail: another activity's comment is left alone" 'POST repos/o/r/issues/42/comments' "$(grep -E '^(POST|PATCH)' "$STUB/requests")"

setup '[]' "$(comment "$STOP_MARKER"$'\nolder text' 'melodic-automation-lanes[bot]' Bot 77)"
run feedback-question-security
check "hold beside a fail comment: label then a new comment" \
  $'POST repos/o/r/issues/42/labels\nPOST repos/o/r/issues/42/comments' "$(grep -E '^(POST|PATCH)' "$STUB/requests")"

setup '[]' '[]'
MODE=status TARGET_URL=https://example.test/run/1 run unresolved-conflict
check "status, unresolved-conflict: exit 0" 0 "$RC"
check "status, unresolved-conflict: one status POST on the head, nothing else" \
  "POST repos/o/r/statuses/$HEAD_A" "$(cat "$STUB/requests")"
has "status, unresolved-conflict: state failure" 'state=failure' "$STUB/calls"
has "status, unresolved-conflict: context names the conflict" 'context=pr-unblock/conflict' "$STUB/calls"
has "status, unresolved-conflict: description says CI does not run" \
  'description=Conflicts with the base branch; CI does not run until they are resolved' "$STUB/calls"
has "status, unresolved-conflict: links the run" 'target_url=https://example.test/run/1' "$STUB/calls"

setup '[]' '[]'
mkdir -p "$STUB/runner"
RUNNER_TEMP="$STUB/runner" MODE=status run unresolved-conflict
check "status in a job: exit 0" 0 "$RC"
check "status in a job: one status POST on the head" "POST repos/o/r/statuses/$HEAD_A" "$(cat "$STUB/requests")"
check "status in a job: the POST went with -i" 1 "$(grep -c -- '^api -i -X POST repos/o/r/statuses/' "$STUB/calls" || true)"
check "status in a job: a reading under github-token" "201 na 4999 na na na" \
  "$(cut -d' ' -f1-6 "$STUB/runner/api-budget/github-token" 2>/dev/null)"

setup '[]' '[]'
MODE=status run unresolved-conflict "$HEAD_B"
check "status on another head: posted on that head" "POST repos/o/r/statuses/$HEAD_B" "$(cat "$STUB/requests")"
check "status without TARGET_URL: no target_url" 0 "$(grep -c target_url "$STUB/calls" || true)"

for reason in "${FAIL_REASONS[@]}"; do
  [[ $reason == unresolved-conflict ]] && continue
  setup '[]' '[]'
  MODE=status run "$reason"
  check "status, $reason: exit 0" 0 "$RC"
  check "status, $reason: one status POST on the head" "POST repos/o/r/statuses/$HEAD_A" "$(cat "$STUB/requests")"
  has "status, $reason: state failure" 'state=failure' "$STUB/calls"
  has "status, $reason: context" "context=$(context_of "$reason")" "$STUB/calls"
  has "status, $reason: description names the reason" "description=Lane stopped: $reason; checked again on a new head" "$STUB/calls"
done

for reason in "${HOLD_REASONS[@]}"; do
  setup '[]' '[]'
  MODE=status run "$reason"
  check "status, held $reason: exit 0" 0 "$RC"
  check "status, held $reason: no gh call" '' "$(cat "$STUB/calls")"
done

setup '[]' '[]'
touch "$STUB/fail_status"
MODE=status run unresolved-conflict
check "status POST fails: exit 1" 1 "$([[ $RC -ne 0 ]] && echo 1 || echo 0)"

setup '[]' '[]'
MODE=status run unresolved-conflict not-a-sha
check "status, malformed head sha: exit 1" 1 "$([[ $RC -ne 0 ]] && echo 1 || echo 0)"
check "status, malformed head sha: no gh call" '' "$(cat "$STUB/calls")"

setup '[]' '[]'
MODE=bogus run unresolved-conflict
check "unknown mode: exit 1" 1 "$([[ $RC -ne 0 ]] && echo 1 || echo 0)"
check "unknown mode: no gh call" '' "$(cat "$STUB/calls")"

publish_case() {
  setup '[]' '[]'
  printf '{"jobs":[{"id":9000,"name":"Address Feedback Select","conclusion":"success","steps":[]},{"id":9001,"name":"%s","conclusion":"%s","steps":[{"name":"Request the lane token","conclusion":"%s"}]}]}' \
    "${REPLY_JOB:-Publish Feedback / Run}" "${2:-failure}" "${3:-failure}" >"$STUB/jobs.json"
  if [[ $1 == - ]]; then echo '[]'; else jq -n --arg m "$1" '[{annotation_level:"failure",message:$m}]'; fi >"$STUB/annotations-9001.json"
  [[ -z ${ROUNDS:-} ]] || printf '%s' "$ROUNDS" >"$STUB/rounds.json"
  [[ -z ${NEW_ROUNDS:-} ]] || printf '%s' "$NEW_ROUNDS" >"$STUB/rounds-new.json"
  GITHUB_RUN_ID=777 MODE=status run feedback-publish-failed
}
MODIFIED='lane-token-denied: the broker answered 403 with reason workflow-modified: .github/workflows/pr-unblock.yml differs from refs/heads/main'
publish_case "$MODIFIED"
check "publish-failed, workflow-modified: exit 0" 0 "$RC"
check "publish-failed, workflow-modified: no status" 0 "$(grep -c statuses "$STUB/requests" || true)"
has "publish-failed, workflow-modified: a notice names the refusal" 'workflow-modified, .github/workflows/pr-unblock.yml' "$STUB/out"
check "publish-failed, workflow-modified: the status-withheld output" status-withheld=true "$(cat "$STUB/github_output")"
OWN_MODIFIED=${MODIFIED/pr-unblock.yml/pr-unblock-address-feedback.yml}
GITHUB_WORKFLOW_REF=o/r/.github/workflows/pr-unblock-address-feedback.yml@refs/heads/main publish_case "$OWN_MODIFIED"
check "publish-failed, workflow-modified for the run's own per-activity file: no status" 0 "$(grep -c statuses "$STUB/requests" || true)"
has "publish-failed, workflow-modified for the run's own per-activity file: a notice names the refusal" 'workflow-modified, .github/workflows/pr-unblock-address-feedback.yml' "$STUB/out"
GITHUB_WORKFLOW_REF=o/r/.github/workflows/pr-unblock.yml@refs/heads/main publish_case "$OWN_MODIFIED"
check "publish-failed, a refusal naming a file the run does not use: posts the failing status" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests")"
REPLY_JOB='publish-feedback / run' publish_case "$MODIFIED"
check "publish-failed, workflow-modified, ids-named reply job: no status" 0 "$(grep -c statuses "$STUB/requests" || true)"
check "publish-failed, workflow-modified, ids-named reply job: the status-withheld output" status-withheld=true "$(cat "$STUB/github_output")"
ROUND='{"name":"pr-unblock / address-feedback","app":{"id":15368}}'
ROUNDS="{\"check_runs\":[$ROUND,$ROUND,$ROUND]}" publish_case "$MODIFIED"
check "publish-failed, workflow-modified at the sweep cap: posts the failing status" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests")"
check "publish-failed, at the sweep cap: no status-withheld output" "" "$(cat "$STUB/github_output")"
NEW_ROUND='{"name":"pr-unblock-address-feedback / address-feedback","app":{"id":15368}}'
ROUNDS="{\"check_runs\":[$ROUND,$ROUND]}" NEW_ROUNDS="{\"check_runs\":[$NEW_ROUND]}" publish_case "$MODIFIED"
check "publish-failed, workflow-modified at the sweep cap across both check names: posts the failing status" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests")"
ROUNDS="{\"check_runs\":[$ROUND]}" NEW_ROUNDS="{\"check_runs\":[$NEW_ROUND]}" publish_case "$MODIFIED"
check "publish-failed, workflow-modified under the cap across both check names: no status" 0 "$(grep -c statuses "$STUB/requests" || true)"
ROUNDS="{\"check_runs\":[$ROUND,$ROUND,{\"name\":\"pr-unblock / address-feedback\",\"app\":{\"id\":1}},{\"name\":\"other\",\"app\":{\"id\":15368}}]}" publish_case "$MODIFIED"
check "publish-failed, workflow-modified under the cap: no status" 0 "$(grep -c statuses "$STUB/requests" || true)"
check "publish-failed, workflow-modified under the cap: the status-withheld output" status-withheld=true "$(cat "$STUB/github_output")"
publish_case 'broker-unreachable: the lanes token broker gave no response'
check "publish-failed, broker unreachable: posts the failing status" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests")"
check "publish-failed, broker unreachable: no status-withheld output" "" "$(cat "$STUB/github_output")"
publish_case 'lane-token-denied: the broker answered 503 with reason github-unavailable'
check "publish-failed, broker 503: posts the failing status" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests")"
check "publish-failed, broker 503: no status-withheld output" "" "$(cat "$STUB/github_output")"
publish_case 'lane-token-denied: the broker answered 403 with reason actor-not-trusted'
check "publish-failed, other 403: posts the failing status" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests")"
check "publish-failed, other 403: no status-withheld output" "" "$(cat "$STUB/github_output")"
publish_case "$MODIFIED" failure success
check "publish-failed, failed after the token step: posts the failing status" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests")"
check "publish-failed, failed after the token step: no status-withheld output" "" "$(cat "$STUB/github_output")"
publish_case -
check "publish-failed, no annotation: posts the failing status" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests")"
check "publish-failed, no annotation: no status-withheld output" "" "$(cat "$STUB/github_output")"
publish_case "$MODIFIED"
touch "$STUB/fail_jobs"
: >"$STUB/github_output"
GITHUB_RUN_ID=777 MODE=status run feedback-publish-failed
check "publish-failed, jobs read fails: exit 0" 0 "$RC"
check "publish-failed, jobs read fails: posts the failing status" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests" | tail -1)"
check "publish-failed, jobs read fails: no status-withheld output" "" "$(cat "$STUB/github_output")"
setup '[]' '[]'
GITHUB_RUN_ID=777 MODE=status run feedback-incomplete
check "status, another reason: no jobs read" "POST repos/o/r/statuses/$HEAD_A" "$(cat "$STUB/requests")"

setup '[]' '[]' '{"config":{"role_labels":{"human-gated":"status: blocked-human"}}}'
mkdir -p "$STUB/ws/docs/conventions"
printf 'tracker: {"config":{"role_labels":{"human-gated":"from-head"}}}\n' >"$STUB/ws/docs/conventions/work-items.yaml"
run feedback-question-design
check "role label: exit 0" 0 "$RC"
has "role label: label from config" 'labels[]=status: blocked-human' "$STUB/calls"
has "role label: comment names it" 'remove the `status: blocked-human` label' "$STUB/bodies"
check "role label: workspace-root config ignored" 0 "$(grep -c from-head "$STUB/calls" || true)"

setup '[]' '[]' '{"config":{"role_labels":{"autonomous-eligible":"go"}}}'
run feedback-question-design
has "role label: absent role defaults to needs-human" 'labels[]=needs-human' "$STUB/calls"

setup '[]' '[]'
printf 'ai_disclaimer: false\n' >"$STUB/ws/.base/docs/conventions/work-items.yaml"
run feedback-question-design
has "role label: a work-items.yaml with no tracker key defaults to needs-human" 'labels[]=needs-human' "$STUB/calls"

setup '[]' '[]'
printf '{"config":{"role_labels":{"human-gated":"from-copy"}}}' >"$STUB/copy.json"
TRACKER_CONFIG="$STUB/copy.json" run feedback-question-design
has "role label: a JSON TRACKER_CONFIG reads as JSON" 'labels[]=from-copy' "$STUB/calls"

setup '[]' '[]' '{not json'
run feedback-question-design
check "role label: unparsable config fails" 1 "$([[ $RC -ne 0 ]] && echo 1 || echo 0)"
check "role label: unparsable config writes nothing" 0 "$(writes)"

for entry in false null 7 '""' '["needs-human"]'; do
  setup '[]' '[]' "{\"config\":{\"role_labels\":{\"human-gated\":$entry}}}"
  run feedback-question-design
  check "role label: present entry $entry fails" 1 "$([[ $RC -ne 0 ]] && echo 1 || echo 0)"
  check "role label: present entry $entry makes no gh call" '' "$(cat "$STUB/calls")"
done

setup '[{"name":"needs-human"}]' "$(bot_marker "$HEAD_A")"
run feedback-question-design
check "re-run on the same head: exit 0" 0 "$RC"
check "re-run on the same head: no write" 0 "$(writes)"

setup '[{"name":"needs-human"}]' "$(comment "$MARKER"$'\n'"<!-- pr-unblock resume-key=$HEAD_A -->"$'\nbody\n\n- Lane code: `feedback-question-design`' 'melodic-automation-lanes[bot]' Bot)"
run feedback-question-design
check "re-run on the same head, lane code label: no write" 0 "$(writes)"

setup '[{"name":"needs-human"}]' "$(bot_marker "$HEAD_B")"
run feedback-question-design
check "labeled, marker for another head: comment only" 'POST repos/o/r/issues/42/comments' "$(grep '^POST' "$STUB/requests")"

setup '[{"name":"needs-human"}]' "$(bot_marker "$HEAD_A" feedback-disputed)"
run ci-fix-round-cap
check "labeled, same head, another reason: comment only" 'POST repos/o/r/issues/42/comments' "$(grep '^POST' "$STUB/requests")"
has "labeled, same head, another reason: comment names the new reason" 'ci-fix-round-cap' "$STUB/bodies"

setup '[]' "$(bot_marker "$HEAD_A")"
run feedback-question-design
check "label removed by a human, same head: escalates again" \
  $'POST repos/o/r/issues/42/labels\nPOST repos/o/r/issues/42/comments' "$(grep '^POST' "$STUB/requests")"

LABEL_THEN_COMMENT=$'POST repos/o/r/issues/42/labels\nPOST repos/o/r/issues/42/comments'
setup '[]' '[]'
touch "$STUB/fail_labels"
run feedback-question-design
check "label write fails: exit 1" 1 "$([[ $RC -ne 0 ]] && echo 1 || echo 0)"
check "label write fails: no comment posted" 0 "$(grep -c '^POST repos/o/r/issues/42/comments$' "$STUB/requests" || true)"

setup '[]' '[]'
echo 1 >"$STUB/fail_comments"
run feedback-question-design
check "comment write fails once: exit 1" 1 "$([[ $RC -ne 0 ]] && echo 1 || echo 0)"
check "comment write fails once: label, then the comment once" "$LABEL_THEN_COMMENT" "$(grep '^POST' "$STUB/requests")"
check "comment write fails once: no back-off" '' "$(cat "$STUB/sleeps" 2>/dev/null)"

exhausted() {
  setup '[]' '[]'
  echo 99 >"$STUB/fail_comments"
  run feedback-question-design
  check "$1: comment write fails: exit 1" 1 "$([[ $RC -ne 0 ]] && echo 1 || echo 0)"
  check "$1: comment write fails: label on, one comment attempt" \
    "$LABEL_THEN_COMMENT" "$(grep '^POST' "$STUB/requests")"
  printf '{"number":42,"labels":[{"name":"needs-human"}]}' >"$STUB/issue.json"
  echo 0 >"$STUB/fail_comments"
  : >"$STUB/requests"
  : >"$STUB/bodies"
}

exhausted "retry after a failed comment"
run feedback-question-design
check "retry after a failed comment: exit 0" 0 "$RC"
check "retry after a failed comment: one comment, no label" 'POST repos/o/r/issues/42/comments' "$(grep '^POST' "$STUB/requests")"

exhausted "label left, later head"
run feedback-question-design "$HEAD_B"
check "label left, later head: exit 0" 0 "$RC"
check "label left, later head: explains the label" 'POST repos/o/r/issues/42/comments' "$(grep '^POST' "$STUB/requests")"
has "label left, later head: comment carries the later resume key" "resume-key=$HEAD_B" "$STUB/bodies"

setup '[{"name":"needs-human"}]' "$(comment "$MARKER"$'\n'"<!-- pr-unblock resume-key=$HEAD_A -->" someone User)"
run feedback-question-design
check "marker written by a user does not count" 'POST repos/o/r/issues/42/comments' "$(grep '^POST' "$STUB/requests")"

setup '[{"name":"needs-human"}]' "$(comment "$MARKER"$'\n'"<!-- pr-unblock resume-key=$HEAD_A -->" 'other-app[bot]' Bot)"
run feedback-question-design
check "marker written by another bot does not count" 'POST repos/o/r/issues/42/comments' "$(grep '^POST' "$STUB/requests")"

setup '[{"name":"needs-human"}]' "$(comment "$MARKER"$'\n'"<!-- pr-unblock resume-key=$HEAD_A -->"$'\n- Reason: `feedback-question-design`' 'other-app[bot]' Bot)"
LBL='other-app[bot]' run feedback-question-design
check "LANES_BOT_LOGIN names the lanes identity: no write" 0 "$(writes)"

setup '[]' '[]'
jq -s . "$SCRIPT_DIR/fixtures/review-threads-pr-19095.json" >"$STUB/threads.json"
run feedback-question-design
check "question: exit 0" 0 "$RC"
check "question: the open threads sit in one collapsed block" \
  $'<details>\n<summary>Open review threads: the disputed finding is one of them</summary>' "$(collapsed | sed -n 1,2p)"
check "question, captured answer for pull request 19095: the collapsed block lists each open thread with its path, line and link" \
  '- `.github/scripts/pr-unblock/report-escalation.sh:424`: https://github.com/melodic-software/claude-code-plugins/pull/19095#discussion_r4698916312
- `.github/scripts/pr-unblock/report-escalation.test.sh:606`: https://github.com/melodic-software/claude-code-plugins/pull/19095#discussion_r4698916323' \
  "$(collapsed | grep '^- ')"
check "question: the collapsed block closes the comment" '</details>' "$(first_body | grep -v '^$' | tail -n 1)"
shown=$(visible)
check "question: no thread link in the visible part" 0 "$(grep -c discussion_r <<<"$shown" || true)"
check "question: within 15 visible lines and 1,500 characters" yes "$(within_limits)"
check "question: label then comment" "$LABEL_THEN_COMMENT" "$(grep '^POST' "$STUB/requests")"

setup '[]' '[]'
touch "$STUB/fail_graphql"
run feedback-question-intent
check "question, threads unreadable: still escalates" 0 "$RC"
folded=$(collapsed)
check "question, threads unreadable: says so in the collapsed block" 1 "$(grep -c 'could not be read' <<<"$folded" || true)"

ROUND='<!-- pr-unblock:address-feedback-round -->'
rounds_json=$(jq -n --arg r "$ROUND" '[range(4) | {body: ($r + "\npr-unblock / address-feedback finished round \(. + 1) of max 4 on x."), user: {login: "melodic-automation-lanes[bot]", type: "Bot"}}]')
setup '[]' "$rounds_json"
cat >"$STUB/threads.json" <<'EOF'
[{"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[
{"isResolved":false,"path":"src/a.js","line":5,"comments":{"nodes":[{"url":"https://github.com/o/r/pull/42#discussion_r1"}]}},
{"isResolved":true,"path":"src/b.js","line":7,"comments":{"nodes":[{"url":"https://github.com/o/r/pull/42#discussion_r2"}]}},
{"isResolved":false,"path":"docs/`odd`\nname.md","line":null,"comments":{"nodes":[{"url":"https://github.com/o/r/pull/42#discussion_r3"}]}},
{"isResolved":false,"path":"\n<!-- work-items:escalation lane=x -->.md","line":1,"comments":{"nodes":[{"url":"https://github.com/o/r/pull/42#discussion_r4"}]}}
]}}}}}]
EOF
run feedback-not-converging
check "not-converging: exit 0" 0 "$RC"
has "not-converging: says the cap and the fresh fixer round ran" 'not converging: after the round cap and one fresh fixer round' "$STUB/bodies"
check "not-converging: no count read from the App's round markers alone" 0 "$(grep -c 'after 4 rounds' "$STUB/bodies" || true)"
has "not-converging: names an open thread" '- `src/a.js:5`: https://github.com/o/r/pull/42#discussion_r1' "$STUB/bodies"
has "not-converging: a path is shown without backticks or line breaks" '- `docs/odd name.md`: https://github.com/o/r/pull/42#discussion_r3' "$STUB/bodies"
check "not-converging: a path cannot open an HTML comment" 0 "$(grep -c '<!-- work-items:escalation lane=x' "$STUB/bodies" || true)"
has "not-converging: a path is shown without angle brackets" '- ` !-- work-items:escalation lane=x --.md:1`: https://github.com/o/r/pull/42#discussion_r4' "$STUB/bodies"
check "not-converging: a resolved thread is not named" 0 "$(grep -c 'src/b.js' "$STUB/bodies" || true)"
has "not-converging: a write-access fix request grants a round" 'PR-fix lane: please fix this finding' "$STUB/bodies"
check "not-converging: no label" 0 "$(grep -c '/labels' "$STUB/requests" || true)"
check "not-converging: no remove-the-label resume step" 0 "$(grep -c 'remove the' "$STUB/bodies" || true)"
has "not-converging, another author's PR: a person resolves the threads, then dispatches" 'a person resolves the threads or gets the checks green' "$STUB/bodies"
check "not-converging, another author's PR: no close named" 0 "$(grep -c 'pr-merge lane closes' "$STUB/bodies" || true)"

setup '[]' '[]'
cat >"$STUB/threads.json" <<'EOF'
[{"data":{"repository":{"pullRequest":{"author":{"login":"melodic-automation-lanes"},"reviewThreads":{"nodes":[
{"isResolved":false,"path":"src/a.js","line":5,"comments":{"nodes":[{"url":"https://github.com/o/r/pull/42#discussion_r1"}]}}
],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}}}]
EOF
run feedback-not-converging
check "not-converging, lanes App PR: exit 0" 0 "$RC"
has "not-converging, lanes App PR: says pr-merge closes it and re-admits the issue" 'The pr-merge lane closes this pull request on its next run and re-admits its issue for a fresh attempt.' "$STUB/bodies"
has "not-converging, lanes App PR: add the human-gated label first to keep it open" 'To keep it open for one more round, first add `needs-human`' "$STUB/bodies"
has "not-converging, lanes App PR: do-not-merge also stops the rounds" 'it also stops the lane'"'"'s rounds' "$STUB/bodies"
check "not-converging, lanes App PR: no retry-on-this-head text" 0 "$(grep -c 'a person resolves the threads or gets the checks green' "$STUB/bodies" || true)"
check "not-converging, lanes App PR: the round grant is named once" 1 "$(grep -c 'PR-fix lane: please fix this finding' "$STUB/bodies" || true)"

setup '[]' '[]'
cat >"$STUB/threads.json" <<'EOF'
[{"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[
{"isResolved":true,"path":"src/old.js","line":1,"comments":{"nodes":[{"url":"https://github.com/o/r/pull/42#discussion_r10"}]}}
],"pageInfo":{"hasNextPage":true,"endCursor":"c1"}}}}}},
{"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[
{"isResolved":false,"path":"src/late.js","line":9,"comments":{"nodes":[{"url":"https://github.com/o/r/pull/42#discussion_r11"}]}}
],"pageInfo":{"hasNextPage":false,"endCursor":"c2"}}}}}}]
EOF
run feedback-not-converging
has "not-converging: asks for the next page by its cursor" 'endCursor=c1' "$STUB/calls"
has "not-converging: names an open thread from a later page" '- `src/late.js:9`: https://github.com/o/r/pull/42#discussion_r11' "$STUB/bodies"
check "not-converging: a later page's thread is not reported as none open" 0 "$(grep -c 'none open now' "$STUB/bodies" || true)"

setup '[]' '[]'
jq -n '[range(12) | {data: {repository: {pullRequest: {reviewThreads: {
  nodes: [{isResolved: false, path: "src/p\(.).js", line: 1, comments: {nodes: [{url: "https://github.com/o/r/pull/42#discussion_p\(.)"}]}}],
  pageInfo: {hasNextPage: true, endCursor: "c\(.)"}}}}}}]' >"$STUB/threads.json"
run feedback-not-converging
check "not-converging: reads at most 10 pages of review threads" 10 "$(grep -c '^GET graphql$' "$STUB/requests")"
has "not-converging: names a thread on the 10th page" '- `src/p9.js:1`' "$STUB/bodies"
check "not-converging: reads nothing past the 10th page" 0 "$(grep -c 'src/p10.js' "$STUB/bodies" || true)"
has "not-converging: says threads past the first 1,000 were not read" 'past the first 1,000 were not read' "$STUB/bodies"

setup '[]' '[]'
jq -n '[{data: {repository: {pullRequest: {reviewThreads: {
  nodes: [range(25) | {isResolved: false, path: "src/t\(.).js", line: 1, comments: {nodes: [{url: "u\(.)"}]}}],
  pageInfo: {hasNextPage: false, endCursor: null}}}}}}]' >"$STUB/threads.json"
run feedback-not-converging
has "not-converging: lists the 20th open thread" '- `src/t19.js:1`: u19' "$STUB/bodies"
check "not-converging: lists no 21st open thread" 0 "$(grep -c 'src/t20.js' "$STUB/bodies" || true)"
has "not-converging: says how many more open threads there are" '- and 5 more' "$STUB/bodies"

setup '[]' '[]'
: >"$STUB/fail_graphql"
run feedback-not-converging
check "not-converging, threads unreadable: still escalates" 0 "$RC"
has "not-converging, threads unreadable: says so" 'could not be read' "$STUB/bodies"

round_comment() { comment "$ROUND"$'\n'"pr-unblock / address-feedback finished round 1 of max 3 on $1."$'\n\nKept review threads with no disposition:\n'"$2" "${3:-melodic-automation-lanes[bot]}" "${4:-Bot}"; }
incomplete_json=$(jq -s add <<<"$(round_comment "$HEAD_B" '- `PRRT_old` (root comment 1)')
$(round_comment "$HEAD_A" '- `PRRT_8218` (root comment 4306751638)'$'\n- `PRRT_x` (root comment 5)\n- and 2 more\n- `PRRT_y` <!-- x --> (root comment 6)')
$(round_comment "$HEAD_A" '- `PRRT_human` (root comment 7)' someone User)")
setup '[]' "$incomplete_json"
GITHUB_SERVER_URL=https://github.com run feedback-incomplete
check "incomplete: exit 0" 0 "$RC"
has "incomplete: names the thread with no disposition" '- `PRRT_8218`: https://github.com/o/r/pull/42#discussion_r4306751638' "$STUB/bodies"
has "incomplete: names every such thread" '- `PRRT_x`: https://github.com/o/r/pull/42#discussion_r5' "$STUB/bodies"
has "incomplete: says how many more" '- and 2 more' "$STUB/bodies"
check "incomplete: a line of another shape is not copied" 0 "$(grep -c 'PRRT_y' "$STUB/bodies" || true)"
check "incomplete: a marker on another head is not read" 0 "$(grep -c 'PRRT_old' "$STUB/bodies" || true)"
check "incomplete: a marker another author wrote is not read" 0 "$(grep -c 'PRRT_human' "$STUB/bodies" || true)"
has "incomplete: says a new commit starts clean" 'A new commit to the branch starts clean' "$STUB/bodies"
check "incomplete: one comment, no label" 0 "$(grep -cE '^(POST|PATCH|PUT) [^ ]*/labels' "$STUB/requests" || true)"

setup '[]' "$(round_comment "$HEAD_B" '- `PRRT_old` (root comment 1)')"
run feedback-incomplete
check "incomplete, no marker on this head: still escalates" 0 "$RC"
has "incomplete, no marker on this head: points at the log" 'none named in the lane' "$STUB/bodies"

setup '[]' '[]'
run repeat-cap not-a-sha
check "rejects a malformed head sha" 1 "$([[ $RC -ne 0 ]] && echo 1 || echo 0)"
check "malformed head sha: no gh call" '' "$(cat "$STUB/calls")"

setup '[]' '[]'
GITHUB_RUN_ID=555 run ci-fix-round-cap
has "fail: names the run that stopped" '- Run: https://github.com/o/r/actions/runs/555' "$STUB/bodies"

clear_case() {
  setup '[]' '[]'
  printf '%s' "$2" >"$STUB/statuses.json"
  set +e
  (cd "$STUB/ws" && env PATH="$TMP/bin:$PATH" STUB="$STUB" GH_TOKEN=t GITHUB_REPOSITORY=o/r HEAD_SHA="$HEAD_A" \
    ACTIVITY="$1" "$SUT" clear) >"$STUB/out" 2>&1
  RC=$?
  set -e
}
GHA='{"login":"github-actions[bot]"}'
clear_case address-feedback "[{\"context\":\"pr-unblock/address-feedback\",\"state\":\"failure\",\"creator\":$GHA}]"
check "clear: exit 0" 0 "$RC"
check "clear: success posted over the failure" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests")"
has "clear: state success" 'state=success' "$STUB/calls"
has "clear: the activity's context" 'context=pr-unblock/address-feedback' "$STUB/calls"
has "clear: the default description names a same-head retry" 'description=The lane ran again on this head and did not stop' "$STUB/calls"
setup '[]' '[]'
printf '%s' "[{\"context\":\"pr-unblock/address-feedback\",\"state\":\"failure\",\"creator\":$GHA}]" >"$STUB/statuses.json"
set +e
(cd "$STUB/ws" && env PATH="$TMP/bin:$PATH" STUB="$STUB" GH_TOKEN=t GITHUB_REPOSITORY=o/r HEAD_SHA="$HEAD_A" \
  ACTIVITY=address-feedback CLEAR_DESCRIPTION=$'pr-verify settled\nthe stop' "$SUT" clear) >"$STUB/out" 2>&1
RC=$?
set -e
check "clear with CLEAR_DESCRIPTION: exit 0" 0 "$RC"
has "clear with CLEAR_DESCRIPTION: the description names the mend, on one line" 'description=pr-verify settled the stop' "$STUB/calls"
clear_case resolve-conflicts "[{\"context\":\"pr-unblock/conflict\",\"state\":\"failure\",\"creator\":$GHA}]"
has "clear: resolve-conflicts clears pr-unblock/conflict" 'context=pr-unblock/conflict' "$STUB/calls"
clear_case fix-ci "[{\"context\":\"pr-unblock/fix-ci\",\"state\":\"success\",\"creator\":$GHA},{\"context\":\"pr-unblock/fix-ci\",\"state\":\"failure\",\"creator\":$GHA}]"
check "clear: the newest is already success, nothing posted" 0 "$(writes)"
clear_case fix-ci "[{\"context\":\"pr-unblock/fix-ci\",\"state\":\"failure\",\"creator\":{\"login\":\"someone\"}}]"
check "clear: another account's status is not the lane's, nothing posted" 0 "$(writes)"
clear_case fix-ci "[{\"context\":\"pr-unblock/fix-ci\",\"state\":\"error\",\"creator\":$GHA}]"
has "clear: an error status is cleared as ci-status fails on it" 'context=pr-unblock/fix-ci' "$STUB/calls"
clear_case fix-ci "[{\"context\":\"pr-unblock/other\",\"state\":\"success\",\"creator\":$GHA}][{\"context\":\"pr-unblock/fix-ci\",\"state\":\"failure\",\"creator\":$GHA}]"
check "clear: a failure on a later page is cleared" "POST repos/o/r/statuses/$HEAD_A" "$(grep '^POST' "$STUB/requests")"
setup '[]' '[]'
: >"$STUB/fail_statuses"
set +e
(cd "$STUB/ws" && env PATH="$TMP/bin:$PATH" STUB="$STUB" GH_TOKEN=t GITHUB_REPOSITORY=o/r HEAD_SHA="$HEAD_A" \
  ACTIVITY=fix-ci "$SUT" clear) >"$STUB/out" 2>&1
RC=$?
set -e
check "clear: a refused status read fails" 1 "$RC"
has "clear: a refused status read is annotated with gh's message, one line" \
  "::error::cannot read the statuses of $HEAD_A: gh: API rate limit exceeded (HTTP 403)%0A100%25 used" "$STUB/out"
check "clear: a refused status read posts nothing" 0 "$(grep -c '^POST' "$STUB/requests" || true)"
has "clear: reads every page" '--paginate' "$STUB/calls"
clear_case fix-ci '[]'
check "clear: no status, nothing posted" 0 "$(writes)"
clear_case bogus '[]'
check "clear: an activity the table does not route fails" 1 "$([[ $RC -ne 0 ]] && echo 1 || echo 0)"
check "clear: an unknown activity makes no gh call" '' "$(cat "$STUB/calls")"

for reason in feedback-question-design protected-path-conflict workflow-staged; do
  setup '[]' "$(comment '<!-- pr-unblock:lane-stopped activity=fix-ci -->'$'\nold' 'melodic-automation-lanes[bot]' Bot 9)"
  run "$reason"
  check "$reason: never runs git" 0 "$(grep -c '^git' "$STUB/calls" || true)"
  check "$reason: never calls the contents API" 0 "$(grep -c 'contents/' "$STUB/calls" || true)"
  check "$reason: writes only the issue, its comments and labels" 0 \
    "$(grep -vE '^(GET|POST) repos/o/r/issues/42(/comments(\?per_page=100)?|/labels)?$|^PATCH repos/o/r/issues/comments/9$|^GET graphql$' "$STUB/requests" | grep -c . || true)"
done

NOTICE='::notice title=hold-label-dequeue::pr=42 label=needs-human outcome='
setup '[]' '[]'
: >"$STUB/queued"
run feedback-question-design
check "queued hold: exits 0" 0 "$RC"
check "queued hold: one read, then the dequeue of its node id" $'queue-read\ndequeue api graphql -f query=mutation($id: ID!) { dequeuePullRequest(input: { id: $id }) { clientMutationId } } -f id=PR_42' "$(cat "$STUB/queue")"
has "queued hold: names the dequeue" "${NOTICE}dequeued" "$STUB/out"
check "queued hold: the label goes on before the queue read" "GET graphql" "$(grep -A1 -m1 '^POST repos/o/r/issues/42/labels$' "$STUB/requests" | tail -1)"

setup '[]' '[]'
run feedback-question-design
check "unqueued hold: exits 0" 0 "$RC"
check "unqueued hold: one read and no dequeue" queue-read "$(cat "$STUB/queue")"
has "unqueued hold: says it was not queued" "${NOTICE}not-queued" "$STUB/out"

setup '[]' '[]'
: >"$STUB/queued"
: >"$STUB/fail_dequeue"
run feedback-question-design
check "refused dequeue: the escalation still exits 0" 0 "$RC"
has "refused dequeue: warns" "::warning::#42: could not dequeue it" "$STUB/out"
has "refused dequeue: names the refusal" "${NOTICE}refused:dequeue-failed" "$STUB/out"
check "refused dequeue: the escalation comment still posts" 1 "$(grep -c '^POST repos/o/r/issues/42/comments$' "$STUB/requests" || true)"

setup '["needs-human"]' '[]'
: >"$STUB/queued"
run feedback-question-intent
check "label already on: no queue read" '' "$(cat "$STUB/queue" 2>/dev/null)"
setup '[]' '[]'
run workflow-staged
check "fail route: no queue read" '' "$(cat "$STUB/queue" 2>/dev/null)"

exit "$FAILED"
