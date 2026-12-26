#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/ready-wait.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

SHA=1111111111111111111111111111111111111111
OTHER=2222222222222222222222222222222222222222
NL=$'\n'
STUB_URL=https://github.com/acme/app/pull/5
EVENTS="com.github.pull_request.review.submitted.v1,com.github.pull_request.state.changed.v1,com.github.pull_request.head.changed.v1,com.github.pull_request.merge_conflict.v1,com.github.pull_request.check_suite.status.changed.v1"
REAL_SLEEP="$(command -v sleep)"
export REAL_SLEEP STUB_URL
export EV_BANNER="$SCRIPT_DIR/fixtures/gh-event-listen-attach.stderr.txt"
export EV_EVENT="$SCRIPT_DIR/fixtures/gh-event-listen-check-suite.jsonl"
export EV_LIMIT="$SCRIPT_DIR/fixtures/gh-event-listen-subscription-limit.stderr.txt"
unset GH_REPO SOURCE_CONTROL_PR_EVENT_TYPES READY_WAIT_ATTACH_TIMEOUT

STUB_DIR="$TEST_TMPDIR/stubs"
mkdir -p "$STUB_DIR"
cat >"$STUB_DIR/sleep" <<'STUB_EOF'
#!/usr/bin/env bash
echo "$*" >>"$STUB_STATE/slept"
STUB_EOF
cat >"$STUB_DIR/gh" <<'STUB_EOF'
#!/usr/bin/env bash
if [[ "$1 $2" == "event listen" ]]; then
  echo "$*" >>"$STUB_STATE/listen-args"
  echo "$$" >>"$STUB_STATE/listen-pid"
  n=$(($(cat "$STUB_STATE/listen.n" 2>/dev/null || echo 0) + 1))
  echo "$n" >"$STUB_STATE/listen.n"
  f="$STUB_STATE/events.$n"
  [[ -f "$f" ]] || f="$STUB_STATE/events"
  [[ -f "$f" ]] || { echo 'event streams are not enabled for this account' >&2 && exit 1; }
  while IFS= read -r step; do
    case "$step" in
      ATTACH) cat "$EV_BANNER" >&2 ;;
      EVENT) cat "$EV_EVENT" ;;
      LIMIT) cat "$EV_LIMIT" >&2 ;;
      LIMIT422) echo 'HTTP 422: Subscription limit exceeded' >&2 ;;
      ERR422) echo 'HTTP 422: Validation Failed' >&2 ;;
      EXIT*) exit "${step#EXIT }" ;;
      HANG) exec "$REAL_SLEEP" 30 ;;
      *) ;;
    esac
  done <"$f"
  exit 0
fi
if [[ "$1 $2 $3" == "event subscription list" ]]; then
  if [[ -n "${STUB_SUBS_LIST:-}" ]]; then
    printf '%s\n' "$STUB_SUBS_LIST"
    exit 0
  fi
  exit 1
fi
if [[ "$1 $2 $3" == "event subscription delete" ]]; then
  [[ -n "${STUB_DELETE_DELAY:-}" ]] && "$REAL_SLEEP" "$STUB_DELETE_DELAY"
  printf '%s\n' "$4" >>"$STUB_STATE/subs-deleted"
  exit 0
fi
if [[ "$1 $2" == "api graphql" && -n "${STUB_SUBS_GQL:-}" && "$*" == *"resource(url:"* ]]; then
  printf '%s\n' "$STUB_SUBS_GQL"
  exit 0
fi
[[ "$1" == api ]] || exit 1
echo "$*" >>"$STUB_STATE/calls"
case "$*" in
*graphql*) kind=queue ;;
*actions/runs*) kind=runs ;;
*pulls/*) kind=heads ;;
*) exit 1 ;;
esac
n=$(($(cat "$STUB_STATE/$kind.n" 2>/dev/null || echo 0) + 1))
echo "$n" >"$STUB_STATE/$kind.n"
line=$(sed -n "${n}p" "$STUB_STATE/$kind")
[[ -n "$line" ]] || line=$(tail -n 1 "$STUB_STATE/$kind")
[[ "$line" == FAIL ]] && exit 1
[[ "$line" == EMPTY ]] && exit 0
[[ "$kind" == runs ]] || line="$line $STUB_URL"
echo "$line"
STUB_EOF
chmod +x "$STUB_DIR/gh" "$STUB_DIR/sleep"

RUN=0
new_state() {
  RUN=$((RUN + 1))
  STATE="$TEST_TMPDIR/state-$RUN"
  mkdir -p "$STATE"
}
wait_in_state() {
  OUT=$(PATH="$STUB_DIR:$PATH" STUB_STATE="$STATE" XDG_STATE_HOME="$STATE/xdg" \
    timeout 30 bash "$SCRIPT" "$@" 2>&1)
  RC=$?
}
run_wait() {
  new_state
  printf '%s\n' "$1" >"$STATE/heads"
  printf '%s\n' "$2" >"$STATE/runs"
  printf '%s\n' "$3" >"$STATE/queue"
  [[ "$4" == - ]] || printf '%s\n' "$4" >"$STATE/events"
  shift 4
  wait_in_state "$@"
}
count() { [[ -e "$STATE/$1" ]] && cat "$STATE/$1" || echo 0; }
slept() { [[ -e "$STATE/slept" ]] && paste -sd, "$STATE/slept" || echo none; }
listener_gone() {
  local p
  while IFS= read -r p; do
    kill -0 "$p" 2>/dev/null && { echo running && return; }
  done <"$STATE/listen-pid"
  echo gone
}

run_wait "$SHA" 0 "" - head --pr 5 --sha "$SHA"
assert_exit "head: a first read that matches ends the wait" 0 "$RC"
assert_eq "head: no event stream is opened when the first read matches" 0 "$(count listen.n)"
assert_contains "head: the head is read over REST, where an unchanged answer is a free 304" \
  "$(cat "$STATE/calls")" "api repos/{owner}/{repo}/pulls/5"

run_wait "$OTHER$NL$OTHER$NL$SHA" 0 "" "ATTACH${NL}EVENT${NL}HANG" head --pr 5 --sha "$SHA"
assert_exit "head: an event wakes a read that matches" 0 "$RC"
assert_eq "head: reads first, once the stream attaches, then after the event" 3 "$(count heads.n)"
assert_eq "head: an event wait never sleeps" none "$(slept)"
assert_contains "head: the stream listens on the pull request's URL" "$(cat "$STATE/listen-args")" "--resource $STUB_URL"
assert_contains "head: the stream listens for the full event set" "$(cat "$STATE/listen-args")" "--event $EVENTS"
assert_contains "head: the stream keeps listening until the wait ends" "$(cat "$STATE/listen-args")" "--follow"
[[ "$(cat "$STATE/listen-args")" =~ --timeout\ (5[0-9]|60)s ]] && bounded=yes || bounded=no
assert_eq "head: the stream is bounded by the 60 s wait" yes "$bounded"
assert_eq "head: the stream is stopped once the wait ends" gone "$(listener_gone)"

run_wait "$OTHER$NL$SHA" 0 "" "ATTACH${NL}HANG" head --pr 5 --sha "$SHA"
assert_exit "head: the read after the stream attaches catches a change made before it" 0 "$RC"
assert_eq "head: two reads" 2 "$(count heads.n)"

run_wait "$OTHER" 0 "" "ATTACH${NL}EXIT 8" head --pr 5 --sha "$SHA"
assert_exit "head: a stream that times out ends the wait" 1 "$RC"
assert_eq "head: one safety read after the timeout" 3 "$(count heads.n)"
assert_eq "head: a timed-out stream is not followed by polling" none "$(slept)"

run_wait "$OTHER$NL$OTHER$NL$SHA" 0 "" "ATTACH${NL}EXIT 8" head --pr 5 --sha "$SHA"
assert_exit "head: the safety read can still see the head" 0 "$RC"

run_wait "$OTHER" 0 "" - head --pr 5 --sha "$SHA"
assert_exit "head: without event streams, a head that never matches times out" 1 "$RC"
assert_eq "head: without event streams, the reads are 10 s apart" "10,10,10,10,10,10" "$(slept)"
assert_eq "head: without event streams, the first read and six more" 7 "$(count heads.n)"

run_wait "$OTHER$NL$OTHER$NL$SHA" 0 "" "LIMIT${NL}EXIT 1" head --pr 5 --sha "$SHA"
assert_exit "head: a stream gh refused for the subscription limit falls back to reads" 0 "$RC"
assert_eq "head: after the limit refusal, the reads are 10 s apart" "10,10" "$(slept)"
assert_contains "head: the limit refusal is reported on one EVENTS-LIMIT line" "$OUT" \
  "ready-wait: EVENTS-LIMIT — gh rejected the event stream, possibly for the account's subscription limit"
assert_eq "head: the EVENTS-LIMIT line prints once" 1 "$(grep -c EVENTS-LIMIT <<<"$OUT")"

export STUB_SUBS_LIST='[{"id":"sub_old_9","resourceUrl":"https://github.com/acme/app/pull/9"}]'
export STUB_SUBS_GQL='{"data":{"s0":{"state":"CLOSED"}}}'
new_state
printf '%s\n' "$OTHER" "$OTHER" "$SHA" >"$STATE/heads"
printf '%s\n' "0" >"$STATE/runs"
: >"$STATE/queue"
printf '%s\n' "LIMIT422" "EXIT 1" >"$STATE/events.1"
printf '%s\n' "ATTACH" "EVENT" "HANG" >"$STATE/events.2"
wait_in_state head --pr 5 --sha "$SHA"
assert_exit "head: HTTP 422 auto-prunes terminal subscriptions and retries event stream once" 0 "$RC"
assert_eq "head: HTTP 422 prune-and-retry opens a second listen" 2 "$(count listen.n)"
assert_eq "head: HTTP 422 prune-and-retry succeeds without sleeping" none "$(slept)"
assert_not_contains "head: HTTP 422 prune-and-retry does not print EVENTS-LIMIT when retry attaches" "$OUT" "EVENTS-LIMIT"
assert_eq "head: HTTP 422 prune-and-retry deleted the terminal subscription" "sub_old_9" "$(cat "$STATE/subs-deleted" 2>/dev/null || true)"

new_state
printf '%s\n' "$OTHER" "$OTHER" "$SHA" >"$STATE/heads"
printf '%s\n' "0" >"$STATE/runs"
: >"$STATE/queue"
printf '%s\n' "LIMIT422" "EXIT 1" >"$STATE/events.1"
printf '%s\n' "ATTACH" "EVENT" "HANG" >"$STATE/events.2"
STUB_DELETE_DELAY=2 wait_in_state head --pr 5 --sha "$SHA"
assert_exit "head: HTTP 422 prune-and-retry after delay still succeeds" 0 "$RC"
t1=$(sed -n '1s/.*--timeout \([0-9]*\)s.*/\1/p' "$STATE/listen-args")
t2=$(sed -n '2s/.*--timeout \([0-9]*\)s.*/\1/p' "$STATE/listen-args")
[[ "$t1" =~ ^[0-9]+$ && "$t2" =~ ^[0-9]+$ && "$t2" -lt "$t1" ]] && shrunk=yes || shrunk=no
assert_eq "head: HTTP 422 retry uses remaining deadline ($t2 < $t1)" yes "$shrunk"

run_wait "$OTHER$NL$SHA" 0 "" "LIMIT422${NL}EXIT 1" head --pr 5 --sha "$SHA"
assert_exit "head: bare HTTP 422 Subscription limit exceeded falls back cleanly after retry also fails" 0 "$RC"
assert_eq "head: bare HTTP 422 tries listen twice when prune frees a subscription" 2 "$(count listen.n)"
assert_contains "head: bare HTTP 422 reports EVENTS-LIMIT when retry also hits limit" "$OUT" "ready-wait: EVENTS-LIMIT"
assert_eq "head: bare HTTP 422 auto-prunes terminal subscriptions" "sub_old_9" "$(cat "$STATE/subs-deleted" 2>/dev/null || true)"

run_wait "$OTHER$NL$SHA" 0 "" "ERR422${NL}EXIT 1" head --pr 5 --sha "$SHA"
assert_exit "head: unrelated HTTP 422 Validation Failed falls back cleanly" 0 "$RC"
assert_not_contains "head: unrelated HTTP 422 does not report EVENTS-LIMIT" "$OUT" "EVENTS-LIMIT"
assert_eq "head: unrelated HTTP 422 does not prune subscriptions" "" "$(cat "$STATE/subs-deleted" 2>/dev/null || true)"
unset STUB_SUBS_LIST STUB_SUBS_GQL

run_wait "$OTHER$NL$SHA" 0 "" "EXIT 1" head --pr 5 --sha "$SHA"
assert_not_contains "head: a stream that fails for another reason is not reported as the limit" "$OUT" "EVENTS-LIMIT"

export READY_WAIT_ATTACH_TIMEOUT=1
run_wait "$OTHER$NL$SHA" 0 "" "HANG" head --pr 5 --sha "$SHA"
unset READY_WAIT_ATTACH_TIMEOUT
assert_exit "head: a stream that never attaches falls back to reads" 0 "$RC"
assert_eq "head: after a stream that never attaches, the reads are 10 s apart" "10" "$(slept)"
assert_eq "head: the stream that never attached is stopped" gone "$(listener_gone)"

run_wait "$SHA${NL}EMPTY${NL}$OTHER" 0 "" "ATTACH${NL}EVENT${NL}HANG" head-left --pr 5 --sha "$SHA"
assert_exit "head-left: an empty read and the old head do not count; a new head does" 0 "$RC"
assert_eq "head-left: three reads" 3 "$(count heads.n)"
assert_contains "head-left: the stream starts once a read names the pull request's URL" \
  "$(cat "$STATE/listen-args")" "--resource $STUB_URL"

run_wait "FAIL" 0 "" - head-left --pr 5 --sha "$SHA"
assert_exit "head-left: failed reads time out" 1 "$RC"
assert_eq "head-left: a failed first read names no URL, so no stream opens" 0 "$(count listen.n)"

run_wait "" "0${NL}2${NL}3${NL}3" "" - push-runs --sha "$SHA"
assert_exit "push-runs: a count held across two reads ends the wait" 0 "$RC"
assert_eq "push-runs: four reads" 4 "$(count runs.n)"
assert_contains "push-runs: the read lists the head's pull_request runs over REST" "$(head -n 1 "$STATE/calls")" \
  "api repos/{owner}/{repo}/actions/runs?head_sha=$SHA&event=pull_request&per_page=100"
assert_eq "push-runs: the reads are 10 s apart" "10,10,10" "$(slept)"

run_wait "" "0" "" - push-runs --sha "$SHA"
assert_exit "push-runs: no runs time out" 1 "$RC"
assert_eq "push-runs: 9 reads over 90 s" 9 "$(count runs.n)"

run_wait "" "FAIL${NL}garbage${NL}1" "" - ready-run --sha "$SHA" --before '[11, 12]'
assert_exit "ready-run: a failed and a non-numeric read count as zero, then a new run ends the wait" 0 "$RC"
assert_contains "ready-run: the query excludes the ids taken before the flip" "$(head -n 1 "$STATE/calls")" "[11, 12] | index(\$id) | not"

run_wait "" "0" "" - ready-run --sha "$SHA" --before '[]'
assert_exit "ready-run: no new run times out" 1 "$RC"
assert_eq "ready-run: 12 reads over 120 s" 12 "$(count runs.n)"

run_wait "" "1" "" - ready-run --sha "$SHA" --before '.[] | halt'
assert_exit "ready-run: --before that is not an id array is refused" 1 "$RC"
assert_file_absent "ready-run: a refused --before makes no gh call" "$STATE/calls"

run_wait "" 0 "OPEN true${NL}OPEN true${NL}MERGED false" "ATTACH${NL}EVENT${NL}HANG" queue --pr 5
assert_exit "queue: the read an event wakes sees the merge" 0 "$RC"
assert_contains "queue: a merge is reported" "$OUT" "merged"
assert_eq "queue: reads first, once the stream attaches, then after the event" 3 "$(count queue.n)"
assert_contains "queue: the read asks for the state and queue membership" "$(cat "$STATE/calls")" "state isInMergeQueue url"
assert_contains "queue: the stream listens for the full event set" "$(cat "$STATE/listen-args")" "--event $EVENTS"
assert_contains "queue: each stream lasts the 600 s safety interval" "$(cat "$STATE/listen-args")" "--timeout 600s"
assert_eq "queue: the stream is stopped once the wait ends" gone "$(listener_gone)"

new_state
printf '%s\n' "OPEN true" "OPEN true" "OPEN false" >"$STATE/queue"
printf '%s\n' ATTACH "EXIT 8" >"$STATE/events.1"
printf '%s\n' ATTACH HANG >"$STATE/events.2"
wait_in_state queue --pr 5
assert_exit "queue: leaving the queue unmerged, which sends no event, is seen by the read after the stream re-attaches" 1 "$RC"
assert_contains "queue: leaving the queue is reported with the state read" "$OUT" "left the merge queue unmerged (OPEN false)"
assert_eq "queue: a timed-out stream re-attaches" 2 "$(count listen.n)"

run_wait "" 0 "OPEN true${NL}OPEN true${NL}MERGED false" - queue --pr 5
assert_exit "queue: without event streams, the reads see the merge" 0 "$RC"
assert_eq "queue: without event streams, the reads are 90 s apart" "90,90" "$(slept)"

run_wait "" 0 "CLOSED false" - queue --pr 5
assert_exit "queue: a closed pull request ends the wait" 1 "$RC"

run_wait "" 0 "FAIL" - queue --pr 5
assert_exit "queue: a failed read ends the wait" 1 "$RC"
assert_contains "queue: a failed read is reported" "$OUT" "read failed"

SEAM_PATH="$TEST_TMPDIR/seam-path"
mkdir -p "$SEAM_PATH"
printf '#!%s\nexit 97\n' "$BASH" >"$SEAM_PATH/gh"
chmod +x "$SEAM_PATH/gh"
STATE="$TEST_TMPDIR/state-seam"
mkdir -p "$STATE"
printf '%s\n' "$SHA" >"$STATE/heads"
GHX_BIN="$STUB_DIR/gh" PATH="$SEAM_PATH:$STUB_DIR:$PATH" STUB_STATE="$STATE" XDG_STATE_HOME="$STATE/xdg" \
  timeout 30 bash "$SCRIPT" head --pr 5 --sha "$SHA" >/dev/null 2>&1
assert_exit "GHX_BIN: the head is read while the gh on PATH fails" 0 "$?"
assert_contains "GHX_BIN: the named gh read the pull request" "$(cat "$STATE/calls")" "pulls/5"

run_wait "$SHA" 0 "" - head --pr 5 --sha abc123
assert_exit "a short sha is refused" 1 "$RC"
run_wait "$SHA" 0 "" - push-runs --pr 5 --sha "$SHA"
assert_exit "--pr outside head, head-left and queue is refused" 1 "$RC"
run_wait "" 0 "MERGED false" - queue --pr 5 --sha "$SHA"
assert_exit "queue: --sha is refused" 1 "$RC"
run_wait "" 0 "MERGED false" - queue
assert_exit "queue: --pr is required" 1 "$RC"
run_wait "$SHA" 0 "" - wait --sha "$SHA"
assert_exit "an unknown subcommand is refused" 1 "$RC"

[[ $FAILED -eq 0 ]] || exit 1
exit 0
