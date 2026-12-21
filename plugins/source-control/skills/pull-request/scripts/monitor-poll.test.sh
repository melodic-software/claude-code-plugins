#!/usr/bin/env bash
# test-scope: lib/fixtures/gh-reads-checks/*/* plugins/source-control/skills/pull-request/scripts/fixtures/*
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
# shellcheck source=plugins/source-control/skills/pull-request/scripts/monitor-poll-test-helpers.sh
source "$SCRIPT_DIR/monitor-poll-test-helpers.sh"

out=$(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" bash "$POLL" --checkout "$CHECKOUT" 2>&1)
assert_exit "no --pr: a usage error" 3 "$?"
out=$(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" bash "$POLL" --pr 5 2>&1)
assert_exit "neither --checkout nor --repo: a usage error" 3 "$?"

out=$(TEST_CHECKOUT="$OUTSIDE" run_poll)
assert_exit "<checkout> names no repository: the watch exits 1" 1 "$?"
[[ -e "$TEST_TMPDIR/count" ]] && read_pr=yes || read_pr=no
assert_eq "<checkout> names no repository: no PR read is made" "no" "$read_pr"

out=$(run_poll)
assert_exit "no baseline: the watch runs to the merge and exits 0" 0 "$?"
assert_not_contains "no baseline: the first poll only records, a is not emitted" "$out" "a: pass"
assert_not_contains "no baseline: the first poll only records, b is not emitted" "$out" "b: pass"
assert_contains "no baseline: the watch completes" "$out" "PR #5 MERGED — watch complete"

out=$(STUB_B=in_progress run_poll --snapshot "$TEST_TMPDIR/baseline")
assert_exit "snapshot run: exits 0 after writing the snapshot" 0 "$?"
snap=$(cat "$TEST_TMPDIR/baseline" 2>/dev/null)
assert_contains "snapshot run: the snapshot holds the finished check" "$snap" "a: pass"
assert_not_contains "snapshot run: the snapshot leaves out the running check" "$snap" "b: "
assert_not_contains "snapshot run: emits no check lines" "$out" "a: pass"

out=$(STUB_B=in_progress STUB_A_NAME='"x\nCI Status: pass"' run_poll --snapshot "$TEST_TMPDIR/forged")
snap=$(cat "$TEST_TMPDIR/forged" 2>/dev/null)
assert_contains "a newline in a check name is shown escaped" "$snap" '"x\nCI Status: pass": pass'
assert_eq "a newline in a check name never forges a check line of its own" "" "$(grep -x 'CI Status: pass' <<<"$snap")"

out=$(run_poll --baseline "$TEST_TMPDIR/baseline")
assert_exit "baseline: the watch runs to the merge and exits 0" 0 "$?"
assert_not_contains "baseline: a snapshot the script wrote is accepted" "$out" "BASELINE-UNREADABLE"
assert_contains "baseline: a check finished in the live read but not the baseline is emitted" "$out" "b: pass"
assert_not_contains "baseline: a check already in the baseline is not re-emitted" "$out" "a: pass"
assert_not_contains "baseline: a running check is not emitted" "$out" "c: "

out=$(run_poll --baseline "$TEST_TMPDIR/missing")
assert_exit "an unreadable baseline: the watch runs to the merge and exits 0" 0 "$?"
assert_contains "an unreadable baseline is reported, so the session runs a full scan" "$out" "BASELINE-UNREADABLE"
assert_contains "an unreadable baseline: the watch completes" "$out" "PR #5 MERGED — watch complete"
assert_not_contains "an unreadable baseline file falls back to record-only (a)" "$out" "a: pass"
assert_not_contains "an unreadable baseline file falls back to record-only (b)" "$out" "b: pass"

printf 'a\tpass\t1m\thttps://x/1\nb\tpass\t1m\thttps://x/2\n' >"$TEST_TMPDIR/malformed"
out=$(run_poll --baseline "$TEST_TMPDIR/malformed")
assert_exit "a malformed baseline: the watch runs to the merge and exits 0" 0 "$?"
assert_contains "a malformed baseline is refused, so the session runs a full scan" "$out" "BASELINE-UNREADABLE"
assert_not_contains "a malformed baseline: a is not re-emitted" "$out" "a: pass"
assert_not_contains "a malformed baseline: b is not re-emitted" "$out" "b: pass"

printf 'b: pass\n' >"$TEST_TMPDIR/handmade"
out=$(run_poll --baseline "$TEST_TMPDIR/handmade")
assert_contains "a hand-written baseline without the marker is refused" "$out" "BASELINE-UNREADABLE"
assert_not_contains "a hand-written baseline: a is not emitted" "$out" "a: pass"

# Required checks pass only on success, skipped or neutral; stale and startup_failure are terminal:
# https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches
for concl in stale startup_failure; do
  out=$(STUB_B_CONCLUSION="\"$concl\"" run_poll --snapshot "$TEST_TMPDIR/snap-$concl")
  assert_exit "snapshot with a $concl run: exits 0" 0 "$?"
  assert_contains "snapshot with a $concl run: the run reads as failed" \
    "$(cat "$TEST_TMPDIR/snap-$concl" 2>/dev/null)" "b: fail"
done

out=$(STUB_B_CONCLUSION=null run_poll --snapshot "$TEST_TMPDIR/snap-null")
assert_exit "snapshot with a completed run and no conclusion: exits 0" 0 "$?"
snap=$(cat "$TEST_TMPDIR/snap-null" 2>/dev/null)
assert_contains "snapshot with a completed run and no conclusion: other checks still read" "$snap" "a: pass"
assert_not_contains "snapshot with a completed run and no conclusion: the run reads as pending" "$snap" "b: "

rm -f "$TEST_TMPDIR/failed-snap"
out=$(STUB_FAIL_CHECKS=1 run_poll --snapshot "$TEST_TMPDIR/failed-snap")
assert_exit "snapshot run with a failed checks read exits non-zero" 1 "$?"
assert_contains "snapshot run with a failed checks read says so" "$out" "SNAPSHOT-FAILED"
[[ -e "$TEST_TMPDIR/failed-snap" ]] && snap_written=yes || snap_written=no
assert_eq "snapshot run with a failed checks read writes no file" "no" "$snap_written"

snap_checks() { tail -n +2 "$TEST_TMPDIR/snap-$1" 2>/dev/null | grep -v '^$'; }
for case in rerun pr-head; do
  out=$(STUB_CASE=$case run_poll --snapshot "$TEST_TMPDIR/snap-$case")
  assert_exit "recorded $case: the snapshot run exits 0" 0 "$?"
  assert_eq "recorded $case: the snapshot holds each finished check with the bucket gh pr checks gave it" \
    "$(jq -r '.[] | select(.bucket != "pending") | "\(.name): \(.bucket)"' "$FIXTURES/$case/gh-pr-checks.json" | sort)" \
    "$(snap_checks "$case")"
done

out=$(STUB_CASE=startup-failure run_poll --snapshot "$TEST_TMPDIR/snap-sf")
assert_exit "recorded startup-failure: the snapshot run exits 0" 0 "$?"
assert_eq "recorded startup-failure: the newest run's skip stands over an older run's cancellation that completed later (D5)" \
  "Mark Lanes: skipping" "$(snap_checks sf | grep '^Mark Lanes: ')"

out=$(STUB_CASE=startup-failure STUB_EDIT=app-gitguardian run_poll --snapshot "$TEST_TMPDIR/snap-app")
assert_eq "edit app-gitguardian: two apps posting one check name stay two checks" \
  $'CI Status: cancel\nCI Status: fail' "$(snap_checks app | grep '^CI Status: ')"

out=$(STUB_CASE=rerun STUB_EDIT=context-pr-verify-state-failure run_poll --snapshot "$TEST_TMPDIR/snap-d10")
assert_eq "edit context-pr-verify-state-failure: of two statuses for one context, only the later created stands (D10)" \
  "pr-verify: fail" "$(snap_checks d10 | grep '^pr-verify: ')"

: >"$TEST_TMPDIR/calls"
out=$(STUB_RATE_LIMIT=1 STUB_CALLS="$TEST_TMPDIR/calls" run_poll)
assert_exit "a rate-limit refusal of the checks read stops the watch with exit 2" 2 "$?"
assert_contains "a rate-limit refusal of the checks read is reported with the seam's message" "$out" \
  "RATE-LIMITED — watch stopped: gh-reads: GitHub rate limit cool-down for 600s more"
assert_not_contains "a rate-limit refusal of the checks read: no comment surface is read after it" \
  "$(cat "$TEST_TMPDIR/calls")" "comments"

TRI="$TEST_TMPDIR/triangular"
git init -q -b feature "$TRI"
git -C "$TRI" remote add origin https://github.com/me/app.git
git -C "$TRI" remote add upstream https://github.com/acme/app.git
fork=$(PATH="$STUB_DIR:$PATH" bash "$SCRIPT_DIR/target-repo.sh" --dir "$TRI" 2>/dev/null)
assert_eq "triangular flow: target-repo.sh resolves the checkout to the fork" "me/app" "$fork"

identity_block() {
  awk -v n="$1" '/^## Resolve PR identity/ { on = 1; next } on && /^## / { exit }
    on && /^```bash/ { if (++i == n) f = 1; next } f && /^```/ { exit } f' "$REF" |
    sed -e "s#<skill-dir>#$SCRIPT_DIR/..#" -e "s#<checkout>#$TRI#" -e 's#<base-owner>/<repo>#acme/app#'
  # shellcheck disable=SC2016 # expands in the generated script
  echo 'echo "PR_NUMBER=$PR_NUMBER OWNER=$OWNER REPO=$REPO"'
}
identity_block 2 >"$TEST_TMPDIR/identity-triangular.sh"
out=$(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" bash "$TEST_TMPDIR/identity-triangular.sh" 2>&1)
assert_exit "triangular identity block: exits 0" 0 "$?"
assert_contains "triangular identity block: finds the PR by its fork-namespaced head on the base" "$out" \
  "PR_NUMBER=17 OWNER=acme REPO=app"
identity_block 1 >"$TEST_TMPDIR/identity-plain.sh"
out=$(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" bash "$TEST_TMPDIR/identity-plain.sh" 2>&1)
assert_exit "plain identity block on a triangular checkout: an empty PR_NUMBER stops it" 1 "$?"
assert_not_contains "plain identity block on a triangular checkout: no identity is printed" "$out" "PR_NUMBER="

BASE_LINE=$(identity_block 2 | grep '^OWNER_REPO=')
assert_eq "triangular flow: the reference names the base repository explicitly" \
  'OWNER_REPO="acme/app"   # the PR'"'"'s target, not the push destination' "$BASE_LINE"
out=$(TEST_CHECKOUT="$TRI" run_poll --repo acme/app)
assert_exit "triangular flow with the base named: the watch runs to the merge and exits 0" 0 "$?"
assert_contains "triangular flow with the base named: the watch completes" "$out" "PR #5 MERGED — watch complete"

out=$(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" bash "$POLL" --pr 5 --checkout "$CHECKOUT" --safety-interval 0 2>&1)
assert_exit "invalid --safety-interval 0: a usage error" 3 "$?"

EV1="$TEST_TMPDIR/ev1"
mkdir -p "$EV1"
mkfifo "$EV1/feed"
exec 4<>"$EV1/feed"
echo in_progress >"$EV1/b_status"
echo 99 >"$EV1/merge_at"
echo 0 >"$EV1/threads"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$EV1/count" \
  STUB_EV_MODE=feed \
  STUB_EV_FEED="$EV1/feed" \
  STUB_EV_ARGS="$EV1/args" \
  STUB_EV_PID="$EV1/pid" \
  STUB_EV_LOG="$EV1/log" \
  STUB_B_FILE="$EV1/b_status" \
  STUB_MERGE_FILE="$EV1/merge_at" \
  STUB_THREADS_FILE="$EV1/threads" \
  STUB_THREADS_COUNT="$EV1/threads_count" \
  timeout 30 bash "$POLL" --pr 5 --interval 60 --safety-interval 60 --checkout "$CHECKOUT" >"$EV1/out" 2>&1) &
mp_pid=$!

wait_count "$EV1/threads_count" 1
sleep 0.4
assert_eq "event stream: two-line gh attach banner does not trigger a spurious second poll" "1" "$(cat "$EV1/count" 2>/dev/null || echo 0)"
assert_eq "event stream: attached before initial poll (no replay gap)" $'attached\npoll:1' "$(head -n 2 "$EV1/log")"
ev_args=$(cat "$EV1/args" 2>/dev/null || true)
assert_contains "event stream: passes --follow" "$ev_args" "--follow"
assert_contains "event stream: passes PR resource URL" "$ev_args" "--resource https://github.com/acme/app/pull/5"
PR_EVENT_TYPES=$(source "${SCRIPT_DIR%/*/*/*}/lib/gh.sh" && printf '%s' "$GH_PR_EVENT_TYPES")
assert_contains "event stream: subscribes to the shared PR event-type set" "$ev_args" "--event $PR_EVENT_TYPES"
assert_eq "event stream: poll 0 ran initial review-threads read" "1" "$(cat "$EV1/threads_count" 2>/dev/null || echo 0)"

printf '%s\n%s\n\n' \
  'Reconnecting to event stream...' \
  'warning: transient stream error, retrying in 1s' >&4
sleep 0.4
assert_eq "event stream: non-JSON stderr diagnostics do not wake a poll" "1" "$(cat "$EV1/count" 2>/dev/null || echo 0)"

echo completed >"$EV1/b_status"
ev_check_suite=$(cat "$EV_CHECK_SUITE_FIXTURE")
printf '%s\n%s\n%s\n' "$ev_check_suite" "$ev_check_suite" "$ev_check_suite" >&4
wait_count "$EV1/count" 2
sleep 0.4
assert_eq "event stream: burst of 3 check_suite events coalesces into 1 poll pass" "2" "$(cat "$EV1/count" 2>/dev/null || echo 0)"
assert_eq "event stream: check_suite wakeup skips non-review thread read" "1" "$(cat "$EV1/threads_count" 2>/dev/null || echo 0)"

echo 2 >"$EV1/threads"
ev_json "com.github.pull_request.review.submitted.v1" >&4
wait_count "$EV1/threads_count" 2
assert_eq "event stream: review.submitted wakes immediately for poll 3" "3" "$(cat "$EV1/count" 2>/dev/null || echo 0)"
assert_eq "event stream: review.submitted triggers immediate thread read" "2" "$(cat "$EV1/threads_count" 2>/dev/null || echo 0)"

echo 4 >"$EV1/merge_at"
ev_json "com.github.pull_request.state.changed.v1" >&4
wait "$mp_pid"
assert_exit "event stream: watch exits 0 on merge" 0 "$?"
ev1_out=$(cat "$EV1/out")
assert_contains "event stream: emits finished check b" "$ev1_out" "b: pass"
assert_contains "event stream: emits immediate review-thread change" "$ev1_out" "REVIEW-THREADS unresolved=2"
assert_contains "event stream: emits merge completion" "$ev1_out" "PR #5 MERGED — watch complete"
ev1_bg_pid=$(cat "$EV1/pid" 2>/dev/null || true)
sleep 0.2
assert_eq "event stream: cleans up background gh event listen on exit" "gone" \
  "$(kill -0 "$ev1_bg_pid" 2>/dev/null && echo running || echo gone)"
exec 4>&-

EV2="$TEST_TMPDIR/ev2"
mkdir -p "$EV2"
out=$(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$EV2/count" \
  STUB_EV_MODE=silent \
  STUB_EV_PID="$EV2/pid" \
  STUB_STATUS_AT=2 \
  STUB_MERGE_AT=3 \
  timeout 15 bash "$POLL" --pr 5 --interval 60 --safety-interval 1 --checkout "$CHECKOUT" 2>&1)
assert_exit "safety timeout: exits 0 when silent stream hits safety poll and merges" 0 "$?"
assert_contains "safety timeout: catches legacy commit status on safety poll" "$out" "ci/legacy: pass"
assert_contains "safety timeout: completes on merge" "$out" "PR #5 MERGED — watch complete"
ev2_bg_pid=$(cat "$EV2/pid" 2>/dev/null || true)
sleep 0.2
assert_eq "safety timeout: cleans up background gh event listen on exit" "gone" \
  "$(kill -0 "$ev2_bg_pid" 2>/dev/null && echo running || echo gone)"

out=$(STUB_EV_MODE=missing run_poll --safety-interval 60)
assert_exit "missing gh event subcommand: falls back and exits 0" 0 "$?"
assert_contains "missing gh event subcommand: watch completes" "$out" "PR #5 MERGED — watch complete"
assert_not_contains "missing gh event subcommand: zero error output to callers" "$out" "unknown command"

out=$(STUB_EV_MODE=403 run_poll --safety-interval 60)
assert_exit "HTTP 403 on gh event listen: falls back and exits 0" 0 "$?"
assert_contains "HTTP 403 on gh event listen: watch completes" "$out" "PR #5 MERGED — watch complete"
assert_not_contains "HTTP 403 on gh event listen: zero error output to callers" "$out" "403"
assert_not_contains "HTTP 403 on gh event listen: not reported as the subscription limit" "$out" "EVENTS-LIMIT"

out=$(STUB_EV_MODE=limit run_poll --safety-interval 60)
assert_exit "subscription limit: falls back and exits 0" 0 "$?"
assert_contains "subscription limit: watch completes" "$out" "PR #5 MERGED — watch complete"
assert_eq "subscription limit: one line reports it, without gh's own text" \
  "EVENTS-LIMIT — gh rejected an event stream, possibly for the account's subscription limit; the watch polls every 0s" \
  "$(grep -E 'EVENTS-LIMIT|HTTP 422|free a slot' <<<"$out")"

out=$(STUB_EV_MODE=limit422 run_poll --safety-interval 60)
assert_exit "bare HTTP 422 Subscription limit exceeded: falls back and exits 0" 0 "$?"
assert_eq "bare HTTP 422 Subscription limit exceeded: reports EVENTS-LIMIT" \
  "EVENTS-LIMIT — gh rejected an event stream, possibly for the account's subscription limit; the watch polls every 0s" \
  "$(grep -E 'EVENTS-LIMIT|HTTP 422|free a slot' <<<"$out")"

EV_422_OTHER="$TEST_TMPDIR/ev-422-other"
mkdir -p "$EV_422_OTHER"
out=$(
  STUB_EV_MODE=422-other \
    STUB_SUBS_LIST='[{"id":"sub_dead_2","resourceUrl":"https://github.com/acme/app/pull/2"}]' \
    STUB_SUBS_GQL='{"data":{"s0":{"state":"MERGED"}}}' \
    STUB_SUBS_DELETED="$EV_422_OTHER/deleted" \
    run_poll --safety-interval 60
)
assert_exit "unrelated HTTP 422 Validation Failed: falls back and exits 0" 0 "$?"
assert_not_contains "unrelated HTTP 422 Validation Failed: not reported as EVENTS-LIMIT" "$out" "EVENTS-LIMIT"
assert_file_absent "unrelated HTTP 422 Validation Failed: does not prune subscriptions" "$EV_422_OTHER/deleted"

EV_PRUNE="$TEST_TMPDIR/ev-prune"
mkdir -p "$EV_PRUNE"
out=$(
  STUB_EV_MODE=limit-then-silent \
    STUB_EV_ATTEMPTS="$EV_PRUNE/attempts" \
    STUB_SUBS_LIST='[{"id":"sub_dead_1","resourceUrl":"https://github.com/acme/app/pull/1"}]' \
    STUB_SUBS_GQL='{"data":{"s0":{"state":"MERGED"}}}' \
    STUB_SUBS_DELETED="$EV_PRUNE/deleted" \
    STUB_EV_PID="$EV_PRUNE/pid" \
    run_poll --safety-interval 1
)
assert_exit "subscription limit auto-prune: prunes terminal slot, retries attach, exits 0" 0 "$?"
assert_eq "subscription limit auto-prune: deleted terminal subscription id" "sub_dead_1" "$(cat "$EV_PRUNE/deleted" 2>/dev/null || true)"
assert_eq "subscription limit auto-prune: retried event attach once" "2" "$(cat "$EV_PRUNE/attempts" 2>/dev/null || echo 0)"
assert_not_contains "subscription limit auto-prune: retry succeeded without EVENTS-LIMIT fallback" "$out" "EVENTS-LIMIT"
sleep 0.2
assert_eq "subscription limit auto-prune: retried listener cleaned up on exit" "gone" "$(all_gone "$EV_PRUNE/pid")"

EV_HANG="$TEST_TMPDIR/ev-hang"
mkdir -p "$EV_HANG"
out=$(MONITOR_POLL_ATTACH_TIMEOUT=1 STUB_EV_MODE=hang STUB_EV_PID="$EV_HANG/pid" run_poll --safety-interval 60)
assert_exit "hung gh event listen attach: falls back after timeout and exits 0" 0 "$?"
assert_contains "hung gh event listen attach: watch completes" "$out" "PR #5 MERGED — watch complete"
hang_pid=$(cat "$EV_HANG/pid" 2>/dev/null || true)
sleep 0.2
assert_eq "hung gh event listen attach: timed-out child is killed" "gone" \
  "$(kill -0 "$hang_pid" 2>/dev/null && echo running || echo gone)"

EV_OFF="$TEST_TMPDIR/ev-off"
mkdir -p "$EV_OFF"
out=$(STUB_EV_MODE=silent STUB_EV_ARGS="$EV_OFF/args-flag" run_poll --no-events)
assert_exit "--no-events: runs cleanly and exits 0" 0 "$?"
assert_file_absent "--no-events: does not start gh event listen" "$EV_OFF/args-flag"

out=$(MONITOR_POLL_EVENTS=0 STUB_EV_MODE=silent STUB_EV_ARGS="$EV_OFF/args-env" run_poll)
assert_exit "MONITOR_POLL_EVENTS=0: runs cleanly and exits 0" 0 "$?"
assert_file_absent "MONITOR_POLL_EVENTS=0: does not start gh event listen" "$EV_OFF/args-env"

out=$(STUB_EV_MODE=silent STUB_EV_ARGS="$EV_OFF/args-snap" run_poll --snapshot "$EV_OFF/snap")
assert_exit "--snapshot: exits 0 without starting event stream" 0 "$?"
assert_file_absent "--snapshot: does not start gh event listen" "$EV_OFF/args-snap"

EV4="$TEST_TMPDIR/ev4"
mkdir -p "$EV4"
mkfifo "$EV4/feed"
exec 5<>"$EV4/feed"
t_start=$SECONDS
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$EV4/count" \
  STUB_EV_MODE=feed \
  STUB_EV_FEED="$EV4/feed" \
  STUB_MERGE_AT=3 \
  timeout 15 bash "$POLL" --pr 5 --interval 1 --safety-interval 60 --checkout "$CHECKOUT" >"$EV4/out" 2>&1) &
mp_pid=$!
wait_count "$EV4/count" 1
printf '__EOF__\n' >&5
wait "$mp_pid"
rc=$?
elapsed=$((SECONDS - t_start))
exec 5>&-
assert_exit "mid-watch EOF: degrades to sleep and exits 0 on merge" 0 "$rc"
assert_contains "mid-watch EOF: watch completes" "$(cat "$EV4/out")" "PR #5 MERGED — watch complete"
assert_eq "mid-watch EOF: slept --interval instead of busy-spinning (>= 2s for 2 waits)" "yes" \
  "$( ((elapsed >= 2)) && echo yes || echo "no (${elapsed}s)")"

EV_B32_SAFE="$TEST_TMPDIR/ev-b32-safe"
mkdir -p "$EV_B32_SAFE"
out=$(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  MONITOR_POLL_BASH_MAJOR=3 \
  GH_STUB_COUNT="$EV_B32_SAFE/count" \
  STUB_EV_MODE=silent \
  STUB_EV_PID="$EV_B32_SAFE/pid" \
  STUB_STATUS_AT=2 \
  STUB_MERGE_AT=3 \
  timeout 15 bash "$POLL" --pr 5 --interval 60 --safety-interval 1 --checkout "$CHECKOUT" 2>&1)
assert_exit "bash 3.2 safety timeout: stream stays open across timeout and exits 0 on merge" 0 "$?"
assert_contains "bash 3.2 safety timeout: catches legacy commit status on safety poll" "$out" "ci/legacy: pass"
assert_contains "bash 3.2 safety timeout: completes on merge" "$out" "PR #5 MERGED — watch complete"

EV_B32_WAKE="$TEST_TMPDIR/ev-b32-wake"
mkdir -p "$EV_B32_WAKE"
mkfifo "$EV_B32_WAKE/feed"
exec 6<>"$EV_B32_WAKE/feed"
echo 99 >"$EV_B32_WAKE/merge_at"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  MONITOR_POLL_BASH_MAJOR=3 \
  GH_STUB_COUNT="$EV_B32_WAKE/count" \
  STUB_EV_MODE=feed \
  STUB_EV_FEED="$EV_B32_WAKE/feed" \
  STUB_MERGE_FILE="$EV_B32_WAKE/merge_at" \
  timeout 15 bash "$POLL" --pr 5 --interval 60 --safety-interval 60 --checkout "$CHECKOUT" >"$EV_B32_WAKE/out" 2>&1) &
mp_pid=$!
wait_count "$EV_B32_WAKE/count" 1
cat "$EV_CHECK_SUITE_FIXTURE" >&6
wait_count "$EV_B32_WAKE/count" 2
echo 3 >"$EV_B32_WAKE/merge_at"
ev_json "com.github.pull_request.state.changed.v1" >&6
wait "$mp_pid"
rc=$?
exec 6>&-
assert_exit "bash 3.2 drain timeout: stream stays open for subsequent event and exits 0" 0 "$rc"
assert_contains "bash 3.2 drain timeout: second event wakes immediately to merge" "$(cat "$EV_B32_WAKE/out")" "PR #5 MERGED — watch complete"

EV_STARVE="$TEST_TMPDIR/ev-starve"
mkdir -p "$EV_STARVE"
mkfifo "$EV_STARVE/feed"
exec 8<>"$EV_STARVE/feed"
echo 99 >"$EV_STARVE/merge_at"
echo 0 >"$EV_STARVE/threads"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$EV_STARVE/count" \
  STUB_EV_MODE=feed \
  STUB_EV_FEED="$EV_STARVE/feed" \
  STUB_MERGE_FILE="$EV_STARVE/merge_at" \
  STUB_THREADS_FILE="$EV_STARVE/threads" \
  STUB_THREADS_COUNT="$EV_STARVE/threads_count" \
  timeout 15 bash "$POLL" --pr 5 --interval 60 --safety-interval 2 --checkout "$CHECKOUT" >"$EV_STARVE/out" 2>&1) &
mp_pid=$!
wait_count "$EV_STARVE/threads_count" 1
echo 3 >"$EV_STARVE/threads"
sleep 0.8
cat "$EV_CHECK_SUITE_FIXTURE" >&8
wait_count "$EV_STARVE/count" 2
sleep 0.8
cat "$EV_CHECK_SUITE_FIXTURE" >&8
wait_count "$EV_STARVE/count" 3
wait_count "$EV_STARVE/threads_count" 2
starve_polls=$(cat "$EV_STARVE/count" 2>/dev/null || echo 0)
assert_eq "persistent safety deadline: non-review events faster than safety interval still run thread read" "2" \
  "$(cat "$EV_STARVE/threads_count" 2>/dev/null || echo 0)"
assert_eq "persistent safety deadline: thread read fired before poll % 4 (<= 4 polls)" "yes" \
  "$( ((starve_polls <= 4)) && echo yes || echo "no ($starve_polls)")"
echo 1 >"$EV_STARVE/merge_at"
ev_json "com.github.pull_request.state.changed.v1" >&8
wait "$mp_pid"
assert_exit "persistent safety deadline: exits 0 on merge" 0 "$?"
assert_contains "persistent safety deadline: emits review-thread change" "$(cat "$EV_STARVE/out")" "REVIEW-THREADS unresolved=3"
exec 8>&-

EV_B32_EOF="$TEST_TMPDIR/ev-b32-eof"
mkdir -p "$EV_B32_EOF"
mkfifo "$EV_B32_EOF/feed"
exec 7<>"$EV_B32_EOF/feed"
t_start=$SECONDS
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  MONITOR_POLL_BASH_MAJOR=3 \
  GH_STUB_COUNT="$EV_B32_EOF/count" \
  STUB_EV_MODE=feed \
  STUB_EV_FEED="$EV_B32_EOF/feed" \
  STUB_MERGE_AT=3 \
  timeout 15 bash "$POLL" --pr 5 --interval 1 --safety-interval 60 --checkout "$CHECKOUT" >"$EV_B32_EOF/out" 2>&1) &
mp_pid=$!
wait_count "$EV_B32_EOF/count" 1
printf '__EOF__\n' >&7
wait "$mp_pid"
rc=$?
elapsed=$((SECONDS - t_start))
exec 7>&-
assert_exit "bash 3.2 mid-watch EOF: degrades to sleep and exits 0 on merge" 0 "$rc"
assert_eq "bash 3.2 mid-watch EOF: slept --interval instead of busy-spinning (>= 2s)" "yes" \
  "$( ((elapsed >= 2)) && echo yes || echo "no (${elapsed}s)")"

EVM="$TEST_TMPDIR/ev-multi"
mkdir -p "$EVM/feed"
mkfifo "$EVM/feed/5" "$EVM/feed/6"
exec 4<>"$EVM/feed/5" 5<>"$EVM/feed/6"
echo 99 >"$EVM/merge_at"
echo 99 >"$EVM/merge_at.6"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$EVM/count" \
  STUB_EV_MODE=feed \
  STUB_EV_FEED_DIR="$EVM/feed" \
  STUB_EV_ARGS="$EVM/args" \
  STUB_EV_PID="$EVM/pid" \
  STUB_MERGE_FILE="$EVM/merge_at" \
  timeout 30 bash "$POLL" --pr 5,6 --interval 1 --safety-interval 60 --checkout "$CHECKOUT" >"$EVM/out" 2>&1) &
mp_pid=$!
wait_count "$EVM/count.6" 1
sleep 2.5
assert_eq "two PRs, event streams: one gh event listen per PR" "2" "$(grep -c . "$EVM/args" 2>/dev/null || echo 0)"
assert_contains "two PRs, event streams: PR 5's stream" "$(cat "$EVM/args" 2>/dev/null)" "--resource https://github.com/acme/app/pull/5 "
assert_contains "two PRs, event streams: PR 6's stream" "$(cat "$EVM/args" 2>/dev/null)" "--resource https://github.com/acme/app/pull/6 "
assert_eq "two PRs, event streams: no --interval poll of PR 5 while both streams are up" "1" "$(cat "$EVM/count" 2>/dev/null || echo 0)"
assert_eq "two PRs, event streams: no --interval poll of PR 6 while both streams are up" "1" "$(cat "$EVM/count.6" 2>/dev/null || echo 0)"
cat "$EV_CHECK_SUITE_FIXTURE" >&5
wait_count "$EVM/count.6" 2
sleep 0.4
assert_eq "two PRs, event streams: PR 6's event polls PR 6" "2" "$(cat "$EVM/count.6" 2>/dev/null || echo 0)"
assert_eq "two PRs, event streams: PR 6's event does not poll PR 5" "1" "$(cat "$EVM/count" 2>/dev/null || echo 0)"
echo 2 >"$EVM/merge_at"
echo 3 >"$EVM/merge_at.6"
ev_json "com.github.pull_request.state.changed.v1" >&4
wait_count "$EVM/count" 2
ev_json "com.github.pull_request.state.changed.v1" >&5
wait "$mp_pid"
assert_exit "two PRs, event streams: the watch exits 0 once both merge" 0 "$?"
assert_contains "two PRs, event streams: PR 5 completes" "$(cat "$EVM/out")" "PR #5 MERGED — watch complete"
assert_contains "two PRs, event streams: PR 6 completes" "$(cat "$EVM/out")" "PR #6 MERGED — watch complete"
sleep 0.2
assert_eq "two PRs, event streams: every gh event listen is cleaned up on exit" "gone" "$(all_gone "$EVM/pid")"
exec 4>&- 5>&-

EVMS="$TEST_TMPDIR/ev-multi-safety"
mkdir -p "$EVMS"
out=$(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$EVMS/count" \
  STUB_EV_MODE=silent \
  STUB_EV_PID="$EVMS/pid" \
  STUB_MERGE_AT=3 \
  timeout 15 bash "$POLL" --pr 5,6 --interval 60 --safety-interval 1 --checkout "$CHECKOUT" 2>&1)
assert_exit "two PRs, silent streams: the safety poll reaches both PRs and the watch exits 0" 0 "$?"
assert_contains "two PRs, silent streams: PR 6 completes on a safety poll" "$out" "PR #6 MERGED — watch complete"
sleep 0.2
assert_eq "two PRs, silent streams: every gh event listen is cleaned up on exit" "gone" "$(all_gone "$EVMS/pid")"

EVMD="$TEST_TMPDIR/ev-multi-drop"
mkdir -p "$EVMD/feed"
mkfifo "$EVMD/feed/5" "$EVMD/feed/6"
exec 4<>"$EVMD/feed/5" 5<>"$EVMD/feed/6"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$EVMD/count" \
  STUB_EV_MODE=feed \
  STUB_EV_FEED_DIR="$EVMD/feed" \
  STUB_EV_PID="$EVMD/pid" \
  STUB_MERGE_AT=3 \
  timeout 15 bash "$POLL" --pr 5,6 --interval 1 --safety-interval 60 --checkout "$CHECKOUT" >"$EVMD/out" 2>&1) &
mp_pid=$!
wait_count "$EVMD/count.6" 1
printf '__EOF__\n' >&4
wait "$mp_pid"
rc=$?
exec 4>&- 5>&-
assert_exit "two PRs, one stream drops: the watch falls back to --interval polling and exits 0" 0 "$rc"
assert_contains "two PRs, one stream drops: PR 6, whose stream stayed up, still completes" "$(cat "$EVMD/out")" \
  "PR #6 MERGED — watch complete"
sleep 0.2
assert_eq "two PRs, one stream drops: the other stream is stopped" "gone" "$(all_gone "$EVMD/pid")"

EVME="$TEST_TMPDIR/ev-multi-ended"
mkdir -p "$EVME/feed"
mkfifo "$EVME/feed/5" "$EVME/feed/6"
exec 4<>"$EVME/feed/5" 5<>"$EVME/feed/6"
echo 99 | tee "$EVME/merge_at" >"$EVME/merge_at.6"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$EVME/count" \
  STUB_EV_MODE=feed \
  STUB_EV_FEED_DIR="$EVME/feed" \
  STUB_MERGE_FILE="$EVME/merge_at" \
  timeout 15 bash "$POLL" --pr 5,6 --interval 60 --safety-interval 60 --checkout "$CHECKOUT" >"$EVME/out" 2>&1) &
mp_pid=$!
wait_count "$EVME/count.6" 1
echo 2 >"$EVME/merge_at"
ev_json "com.github.pull_request.state.changed.v1" >&4
wait_count "$EVME/count" 2
sleep 0.5
printf '__EOF__\n' >&4
sleep 0.5
echo 2 >"$EVME/merge_at.6"
ev_json "com.github.pull_request.state.changed.v1" >&5
wait "$mp_pid"
rc=$?
exec 4>&- 5>&-
assert_exit "two PRs, a merged PR's stream ends: the other PR's next event still wakes the watch" 0 "$rc"
assert_contains "two PRs, a merged PR's stream ends: PR 6 completes on its event" "$(cat "$EVME/out")" \
  "PR #6 MERGED — watch complete"

EVMF="$TEST_TMPDIR/ev-multi-fail"
mkdir -p "$EVMF"
out=$(STUB_EV_MODE=silent STUB_EV_MODE_6=403 STUB_EV_PID="$EVMF/pid" run_poll --pr 6 --safety-interval 60)
assert_exit "two PRs, one stream refused: falls back to --interval polling and exits 0" 0 "$?"
assert_contains "two PRs, one stream refused: PR 6 completes" "$out" "PR #6 MERGED — watch complete"
assert_not_contains "two PRs, one stream refused: zero error output to callers" "$out" "403"
sleep 0.2
assert_eq "two PRs, one stream refused: the attached stream is stopped" "gone" "$(all_gone "$EVMF/pid")"

out=$(STUB_EV_MODE=silent STUB_EV_MODE_6=limit run_poll --pr 6 --safety-interval 60)
assert_contains "two PRs, one stream rejected for the limit: the line opens with its PR" "$out" "PR #6 EVENTS-LIMIT — "

EVMR="$TEST_TMPDIR/ev-multi-race"
mkdir -p "$EVMR"
awk '/^EV_ATTACH_TIMEOUT=/{on=1} /^for \(\(i = 0; i < npr; i\+\+\)\)/{exit} on' "$POLL" >"$EVMR/ev-funcs.sh"
# shellcheck disable=SC2034,SC2154,SC2317,SC2329 # globals and ev_listen are used by, and ev_active set by, the sourced functions
(
  PATH="$STUB_DIR:$PATH" STUB_EV_MODE=silent STUB_EV_PID="$EVMR/pid"
  export PATH STUB_EV_MODE STUB_EV_PID
  OWNER=acme REPO=app GH_PR_EVENT_TYPES=x INTERVAL=0
  PRS=({1..20}) npr=20
  # shellcheck source=/dev/null
  source "$EVMR/ev-funcs.sh"
  eval "$(declare -f ev_listen | sed '1s/^ev_listen/ev_listen_real/')"
  ev_listen() {
    if [[ "$1" == 1 ]]; then
      printf '1 __END__\n'
      return 0
    fi
    sleep 0.3
    ev_listen_real "$1"
  }
  ev_start
  echo "active=$ev_active" >"$EVMR/state"
)
sleep 1
assert_eq "many PRs, first stream ends mid-attach: the attach fails" "active=0" "$(cat "$EVMR/state" 2>/dev/null)"
assert_eq "many PRs, first stream ends mid-attach: every listener is stopped" "gone" "$(all_gone "$EVMR/pid")"
[[ -f "$EVMR/pid" ]] && while IFS= read -r p; do kill "$p" 2>/dev/null || true; done <"$EVMR/pid"

[[ $FAILED -eq 0 ]] || exit 1
exit 0
