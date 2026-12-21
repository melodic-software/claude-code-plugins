#!/usr/bin/env bash
# test-scope: lib/fixtures/gh-reads-checks/*/*
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_repo_root="$SCRIPT_DIR"
while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
[[ -n "$_repo_root" ]] || {
  echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
  exit 2
}
export FIXTURES="$_repo_root/lib/fixtures/gh-reads-checks"
REF="${SCRIPT_DIR%/*/*/*}/reference/providers/github/pull-request/monitor.md"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
export TMPDIR="$TEST_TMPDIR"

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not installed"

STUB_DIR="$TEST_TMPDIR/stubs"
mkdir -p "$STUB_DIR"

CHECKOUT="$TEST_TMPDIR/checkout" OUTSIDE="$TEST_TMPDIR/outside"
git init -q "$CHECKOUT"
git -C "$CHECKOUT" remote add origin https://github.com/acme/app.git
mkdir -p "$OUTSIDE"
export GIT_CEILING_DIRECTORIES="$TEST_TMPDIR"
unset GH_REPO SOURCE_CONTROL_PR_EVENT_TYPES

PLUGIN="$TEST_TMPDIR/plugin"
mkdir -p "$PLUGIN/skills/pull-request/scripts" "$PLUGIN/scripts" "$PLUGIN/lib"
cp -p "$SCRIPT_DIR/monitor-poll.sh" "$SCRIPT_DIR/target-repo.sh" "$PLUGIN/skills/pull-request/scripts/"
cp -p "${SCRIPT_DIR%/*/*/*}/lib/github-remote.sh" "${SCRIPT_DIR%/*/*/*}/lib/gh.sh" \
  "${SCRIPT_DIR%/*/*/*}/lib/gh-reads-checks.sh" "${SCRIPT_DIR%/*/*/*}/lib/check-rollup.jq" "$PLUGIN/lib/"
cat >"$PLUGIN/scripts/source-control-review-threads" <<'THREADS_EOF'
#!/usr/bin/env bash
unresolved=0
if [[ -n "${STUB_THREADS_FILE:-}" && -f "$STUB_THREADS_FILE" ]]; then
  unresolved=$(cat "$STUB_THREADS_FILE")
fi
# Counted after the read, so a test that waits on the count may then change the value.
if [[ -n "${STUB_THREADS_COUNT:-}" ]]; then
  tc=$(cat "$STUB_THREADS_COUNT" 2>/dev/null || echo 0)
  echo $((tc + 1)) >"$STUB_THREADS_COUNT"
fi
echo "THREADS_OK unresolved=$unresolved"
THREADS_EOF
chmod +x "$PLUGIN/scripts/source-control-review-threads"
POLL="$PLUGIN/skills/pull-request/scripts/monitor-poll.sh"

EV_FIXTURES="$SCRIPT_DIR/fixtures"
EV_BANNER_FIXTURE="$EV_FIXTURES/gh-event-listen-attach.stderr.txt"
EV_CHECK_SUITE_FIXTURE="$EV_FIXTURES/gh-event-listen-check-suite.jsonl"
EV_LIMIT_FIXTURE="$EV_FIXTURES/gh-event-listen-subscription-limit.stderr.txt"
CODEX_SUMMARY_FIXTURE="$EV_FIXTURES/codex-review-summary-comment.json"
PR_RESPONSE_FIXTURE="$EV_FIXTURES/github-pull-response.json"
export EV_BANNER_FIXTURE EV_LIMIT_FIXTURE PR_RESPONSE_FIXTURE

ev_json() {
  jq -c --arg t "$1" '.type = $t' "$EV_CHECK_SUITE_FIXTURE"
}

cat >"$STUB_DIR/gh" <<'STUB_EOF'
#!/usr/bin/env bash
if [[ "$1 $2" == "event listen" ]]; then
  # One stream per PR: STUB_EV_MODE_<n> overrides STUB_EV_MODE, STUB_EV_FEED_DIR/<n> STUB_EV_FEED.
  ev_pr=$* ev_pr=${ev_pr##*/pull/} ev_pr=${ev_pr%% *}
  [[ -n "${STUB_EV_ARGS:-}" ]] && printf '%s\n' "$*" >>"$STUB_EV_ARGS"
  [[ -n "${STUB_EV_PID:-}" ]] && printf '%s\n' "$$" >>"$STUB_EV_PID"
  ev_mode_var=STUB_EV_MODE_$ev_pr
  ev_feed=${STUB_EV_FEED_DIR:+$STUB_EV_FEED_DIR/$ev_pr}
  case "${!ev_mode_var:-${STUB_EV_MODE:-}}" in
  feed)
    [[ -n "${STUB_EV_LOG:-}" ]] && echo "attached" >>"$STUB_EV_LOG"
    cat "$EV_BANNER_FIXTURE" >&2
    while IFS= read -r ev_line; do
      [[ "$ev_line" == "__EOF__" ]] && exit 0
      printf '%s\n' "$ev_line"
    done <"${ev_feed:-$STUB_EV_FEED}"
    exit 0
    ;;
  silent)
    cat "$EV_BANNER_FIXTURE" >&2
    exec sleep 60
    ;;
  missing)
    echo 'unknown command "event" for "gh"' >&2
    exit 1
    ;;
  403)
    echo "gh: HTTP 403 Forbidden: Event Streams preview access required" >&2
    exit 1
    ;;
  limit)
    cat "$EV_LIMIT_FIXTURE" >&2
    exit 1
    ;;
  hang)
    exec sleep 60
    ;;
  *)
    exit 1
    ;;
  esac
fi
if [[ "$1 $2" == "repo set-default" ]]; then
  echo "No default remote repository has been set." >&2
  exit 0
fi
if [[ "$1 $2" == "api repos/me/app" ]]; then
  echo acme/app
  exit 0
fi
# The PR on acme/app has the cross-repository head me:feature; a bare branch finds nothing.
if [[ "$1 $2" == "pr view" ]]; then
  [[ "$3" == me:feature && " $* " == *" -R acme/app "* ]] && { echo 17; exit 0; }
  echo "no pull requests found for branch \"$3\"" >&2
  exit 1
fi
[[ "$1" == api && " $* " == *" repos/acme/app/"* ]] || exit 1
[[ -n "${STUB_CALLS:-}" ]] && printf '%s\n' "$*" >>"$STUB_CALLS"
# What `gh api -i` prints on a 200: the headers, a blank line, then the body.
reply() { printf 'HTTP/2.0 200 OK\r\n\r\n%s\n' "$1"; }
# The commit's checks: with STUB_CASE, the recorded pages of lib/fixtures/gh-reads-checks/<case> (STUB_EDIT
# serves a page's named edit in its place); without it, three runs a, b and c and the legacy status.
checks_body() {
  local p=1 f n
  if [[ -n "${STUB_CASE:-}" ]]; then
    while [[ -f $FIXTURES/$STUB_CASE/$1-$p.json ]]; do
      f=$FIXTURES/$STUB_CASE/$1-$p.json
      [[ -n ${STUB_EDIT:-} && -f $FIXTURES/$STUB_CASE/$1-$p.edit-$STUB_EDIT.json ]] &&
        f=$FIXTURES/$STUB_CASE/$1-$p.edit-$STUB_EDIT.json
      cat "$f"
      p=$((p + 1))
    done
    return
  fi
  case $1 in
  runs) echo '{"workflow_runs":[]}' ;;
  check-runs)
    if [[ -n "${STUB_B_FILE:-}" && -f "$STUB_B_FILE" ]]; then
      b_status=$(cat "$STUB_B_FILE")
    else
      b_status=${STUB_B:-completed}
    fi
    b_conclusion=null
    [[ "$b_status" == completed ]] && b_conclusion=${STUB_B_CONCLUSION:-'"success"'}
    if [[ -n "${STUB_C_FILE:-}" && -f "$STUB_C_FILE" ]]; then
      c_status=$(cat "$STUB_C_FILE")
    else
      c_status=${STUB_C:-in_progress}
    fi
    c_conclusion=null
    [[ "$c_status" == completed ]] && c_conclusion=${STUB_C_CONCLUSION:-'"success"'}
    echo '{"check_runs":[
    {"name":'"${STUB_A_NAME:-\"a\"}"',"check_suite":{"id":1},"started_at":"2026-01-01T00:00:00Z","status":"completed","conclusion":"success"},
    {"name":"b","check_suite":{"id":1},"started_at":"2026-01-01T00:00:00Z","status":"'"$b_status"'","conclusion":'"$b_conclusion"'},
    {"name":"c","check_suite":{"id":1},"started_at":"2026-01-01T00:00:00Z","status":"'"$c_status"'","conclusion":'"$c_conclusion"'}]}'
    ;;
  status)
    n=$(cat "$GH_STUB_COUNT" 2>/dev/null || echo 0)
    if [[ -n "${STUB_STATUS_AT:-}" && "$n" -ge "$STUB_STATUS_AT" ]]; then
      echo '{"statuses":[{"context":"ci/legacy","state":"success"}]}'
    else
      echo '{"statuses":[]}'
    fi
    ;;
  esac
}
checks_kind=""
case "$*" in
*/actions/runs\?head_sha=*) checks_kind=runs ;;
*/check-runs\?*) checks_kind=check-runs ;;
*/commits/*/status\?*) checks_kind=status ;;
esac
if [[ -n "$checks_kind" ]]; then
  if [[ -n "${STUB_RATE_LIMIT:-}" ]]; then
    echo 'gh-reads: GitHub rate limit cool-down for 600s more (until epoch 1796262804, cooldown-core); not called' >&2
    exit 75
  fi
  [[ "$2" == --paginate && -z "${STUB_FAIL_CHECKS:-}" ]] || exit 1
  checks_body "$checks_kind"
  exit 0
fi
# PR 5 counts its reads in GH_STUB_COUNT and reads STUB_MERGE_FILE; any other PR <n> uses <file>.<n>.
pr_n=$* pr_n=${pr_n##*/pulls/}
case "$*" in
*/pulls/[0-9]*)
  [[ "$pr_n" =~ ^[0-9]+$ ]] || { reply '[]'; exit 0; }
  sfx=""
  [[ "$pr_n" == 5 ]] || sfx=.$pr_n
  n=$(cat "$GH_STUB_COUNT$sfx" 2>/dev/null || echo 0)
  n=$((n + 1))
  echo "$n" >"$GH_STUB_COUNT$sfx"
  [[ -n "${STUB_EV_LOG:-}" ]] && echo "poll:$n" >>"$STUB_EV_LOG"
  merge_at=${STUB_MERGE_AT:-2}
  if [[ -n "${STUB_MERGE_FILE:-}" && -f "$STUB_MERGE_FILE$sfx" ]]; then
    merge_at=$(cat "$STUB_MERGE_FILE$sfx")
  fi
  [[ "$n" -lt "$merge_at" ]] && merged=false || merged=true
  head_sha=1111111111111111111111111111111111111111
  if [[ -n "${STUB_HEAD_SHA_FILE:-}" && -f "$STUB_HEAD_SHA_FILE" ]]; then
    head_sha=$(cat "$STUB_HEAD_SHA_FILE")
  fi
  [[ -n "${STUB_CASE:-}" ]] && head_sha=$(jq -r .sha "$FIXTURES/$STUB_CASE/status-1.json")
  ms=""
  if [[ -n "${STUB_MERGEABLE_STATE_FILE:-}" && -f "$STUB_MERGEABLE_STATE_FILE" ]]; then
    ms=$(cat "$STUB_MERGEABLE_STATE_FILE")
  elif [[ -n "${STUB_MERGEABLE_STATE:-}" ]]; then
    ms=$STUB_MERGEABLE_STATE
  fi
  if [[ -n "$ms" ]]; then
    reply "$(jq -c --argjson merged "$merged" --arg sha "$head_sha" --arg ms "$ms" \
      '.state = "open" | .merged = $merged | .head.sha = $sha | .mergeable_state = $ms' "$PR_RESPONSE_FIXTURE")"
  else
    reply '{"state":"open","merged":'"$merged"',"head":{"sha":"'"$head_sha"'"}}'
  fi
  ;;
*/issues/[0-9]*/comments*)
  if [[ -n "${STUB_ISSUE_COMMENTS_FILE:-}" && -f "$STUB_ISSUE_COMMENTS_FILE" ]]; then
    reply "$(cat "$STUB_ISSUE_COMMENTS_FILE")"
  else
    reply '[]'
  fi
  ;;
*) reply '[]' ;;
esac
exit 0
STUB_EOF
chmod +x "$STUB_DIR/gh"

run_poll() {
  rm -f "$TEST_TMPDIR/count"
  (cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" GH_STUB_COUNT="$TEST_TMPDIR/count" \
    timeout 30 bash "$POLL" --pr 5 --interval 0 --checkout "${TEST_CHECKOUT:-$CHECKOUT}" "$@" 2>&1)
}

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

wait_count() {
  local file="$1" target="$2"
  for _ in $(seq 100); do
    [[ "$(cat "$file" 2>/dev/null || echo 0)" -ge "$target" ]] && return 0
    sleep 0.05
  done
  return 1
}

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

all_gone() {
  local p
  while IFS= read -r p; do
    kill -0 "$p" 2>/dev/null && echo "running $p" && return
  done <"$1"
  echo gone
}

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

SETL="$TEST_TMPDIR/until-settled"
mkdir -p "$SETL"
echo in_progress >"$SETL/b"
echo in_progress >"$SETL/c"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETL/count" \
  STUB_THREADS_COUNT="$SETL/tcount" \
  STUB_MERGE_AT=99 \
  STUB_B_FILE="$SETL/b" \
  STUB_C_FILE="$SETL/c" \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETL/out" 2>&1) &
mp_pid=$!
wait_count "$SETL/tcount" 1
echo completed >"$SETL/b"
wait_count "$SETL/count" 2
sleep 0.3
if kill -0 "$mp_pid" 2>/dev/null; then
  still_running=yes
else
  still_running=no
fi
assert_eq "--until-settled: stays alive after partial pass while c is still pending" "yes" "$still_running"
echo completed >"$SETL/c"
wait "$mp_pid"
rc=$?
out=$(cat "$SETL/out")
assert_exit "--until-settled: exits 0 once every pending check settles" 0 "$rc"
assert_contains "--until-settled: prints intermediate b pass" "$out" "b: pass"
assert_contains "--until-settled: prints final c pass" "$out" "c: pass"
assert_not_contains "--until-settled: does not wait for merge" "$out" "MERGED"

SETF="$TEST_TMPDIR/until-settled-fail"
mkdir -p "$SETF"
echo in_progress >"$SETF/b"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETF/count" \
  STUB_THREADS_COUNT="$SETF/tcount" \
  STUB_MERGE_AT=99 \
  STUB_B_FILE="$SETF/b" \
  STUB_B_CONCLUSION='"failure"' \
  STUB_C=in_progress \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETF/out" 2>&1) &
mp_pid=$!
wait_count "$SETF/tcount" 1
echo completed >"$SETF/b"
wait "$mp_pid"
rc=$?
out=$(cat "$SETF/out")
assert_exit "--until-settled fail-fast: exits 0 immediately on check failure" 0 "$rc"
assert_contains "--until-settled fail-fast: emits the failing check" "$out" "b: fail"
assert_not_contains "--until-settled fail-fast: did not wait for c or merge" "$out" "MERGED"

SETT="$TEST_TMPDIR/until-settled-threads"
mkdir -p "$SETT"
echo 0 >"$SETT/threads"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETT/count" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C=in_progress \
  STUB_THREADS_FILE="$SETT/threads" \
  STUB_THREADS_COUNT="$SETT/tcount" \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 0 --until-settled --checkout "$CHECKOUT" >"$SETT/out" 2>&1) &
mp_pid=$!
wait_count "$SETT/tcount" 1
echo 1 >"$SETT/threads"
wait "$mp_pid"
rc=$?
out=$(cat "$SETT/out")
assert_exit "--until-settled threads: exits 0 immediately on thread count change" 0 "$rc"
assert_contains "--until-settled threads: emits REVIEW-THREADS line" "$out" "REVIEW-THREADS unresolved=1"

out=$(STUB_MERGE_AT=99 STUB_B=completed STUB_C=completed run_poll --no-events --until-settled)
assert_exit "--until-settled already-settled: exits 0 after confirming settled across 2 polls" 0 "$?"
assert_eq "--until-settled already-settled: two consecutive settled polls performed" "2" "$(cat "$TEST_TMPDIR/count")"
assert_contains "--until-settled already-settled: prints SETTLED summary with pass/fail counts" "$out" \
  "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

out=$(STUB_MERGE_AT=99 STUB_B=completed STUB_B_CONCLUSION='"failure"' STUB_C=completed run_poll --no-events --until-settled)
assert_exit "--until-settled already-settled with failure: exits 0" 0 "$?"
assert_contains "--until-settled already-settled with failure: reports fail=1 in SETTLED summary" "$out" \
  "SETTLED 1111111111111111111111111111111111111111 pass=2 fail=1"

SETC="$TEST_TMPDIR/until-settled-codex-clean"
mkdir -p "$SETC"
echo '[]' >"$SETC/comments"
echo in_progress >"$SETC/c"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETC/count" \
  STUB_THREADS_COUNT="$SETC/tcount" \
  STUB_ISSUE_COMMENTS_FILE="$SETC/comments" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C_FILE="$SETC/c" \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETC/out" 2>&1) &
mp_pid=$!
wait_count "$SETC/tcount" 1
jq -c '[. | .updated_at = "2099-01-01T00:00:00Z"]' "$CODEX_SUMMARY_FIXTURE" >"$SETC/comments"
wait_count "$SETC/count" 2
sleep 0.3
if kill -0 "$mp_pid" 2>/dev/null; then
  still_running=yes
else
  still_running=no
fi
assert_eq "--until-settled: clean zero-finding Codex summary does not wake early while c is pending" "yes" "$still_running"
echo completed >"$SETC/c"
wait "$mp_pid"
rc=$?
out=$(cat "$SETC/out")
assert_exit "--until-settled: exits 0 after clean Codex summary once c settles" 0 "$rc"
assert_contains "--until-settled: clean Codex summary is still printed" "$out" "COMMENT chatgpt-codex-connector[bot] #7893119087"
assert_contains "--until-settled: prints SETTLED line after c finishes" "$out" "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

SETD="$TEST_TMPDIR/until-settled-codex-findings"
mkdir -p "$SETD"
echo '[]' >"$SETD/comments"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETD/count" \
  STUB_THREADS_COUNT="$SETD/tcount" \
  STUB_ISSUE_COMMENTS_FILE="$SETD/comments" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C=in_progress \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETD/out" 2>&1) &
mp_pid=$!
wait_count "$SETD/tcount" 1
jq -c '[. | .id = 7893119088 | .updated_at = "2099-01-01T00:00:00Z" | .body |= (sub("\"has_any_findings\":false"; "\"has_any_findings\":true") | sub("\"has_unresolved_findings\":false"; "\"has_unresolved_findings\":true"))]' "$CODEX_SUMMARY_FIXTURE" >"$SETD/comments"
wait "$mp_pid"
rc=$?
out=$(cat "$SETD/out")
assert_exit "--until-settled: Codex summary with findings wakes immediately while c is pending" 0 "$rc"
assert_contains "--until-settled: prints Codex findings comment" "$out" "COMMENT chatgpt-codex-connector[bot] #7893119088"
assert_not_contains "--until-settled: did not print SETTLED on urgent comment wake" "$out" "SETTLED "

SETR="$TEST_TMPDIR/until-settled-codex-running"
mkdir -p "$SETR"
echo '[]' >"$SETR/comments"
echo in_progress >"$SETR/c"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETR/count" \
  STUB_THREADS_COUNT="$SETR/tcount" \
  STUB_ISSUE_COMMENTS_FILE="$SETR/comments" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C_FILE="$SETR/c" \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETR/out" 2>&1) &
mp_pid=$!
wait_count "$SETR/tcount" 1
jq -c '[. | .id = 7893119089 | .updated_at = "2099-01-01T00:00:00Z" | .body |= (sub("\"has_any_findings\":false"; "\"has_any_findings\":null") | sub("\"has_unresolved_findings\":false"; "\"has_unresolved_findings\":null") | sub("\"status\":\"completed\""; "\"status\":\"running\""))]' "$CODEX_SUMMARY_FIXTURE" >"$SETR/comments"
wait_count "$SETR/count" 2
sleep 0.3
if kill -0 "$mp_pid" 2>/dev/null; then
  still_running=yes
else
  still_running=no
fi
assert_eq "--until-settled: Codex running placeholder does not wake early while c is pending" "yes" "$still_running"
echo completed >"$SETR/c"
wait "$mp_pid"
rc=$?
out=$(cat "$SETR/out")
assert_exit "--until-settled: exits 0 after Codex running placeholder once c settles" 0 "$rc"
assert_contains "--until-settled: Codex running placeholder comment is still printed" "$out" "COMMENT chatgpt-codex-connector[bot] #7893119089"
assert_contains "--until-settled: prints SETTLED after Codex running placeholder" "$out" "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

SETL="$TEST_TMPDIR/until-settled-codex-lookalike"
mkdir -p "$SETL"
echo '[]' >"$SETL/comments"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETL/count" \
  STUB_THREADS_COUNT="$SETL/tcount" \
  STUB_ISSUE_COMMENTS_FILE="$SETL/comments" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C=in_progress \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETL/out" 2>&1) &
mp_pid=$!
wait_count "$SETL/tcount" 1
jq -c '[. | .id = 7893119090 | .updated_at = "2099-01-01T00:00:00Z" | .user.login = "chatgpt-codex-connector-x" | .user.type = "User"]' "$CODEX_SUMMARY_FIXTURE" >"$SETL/comments"
wait "$mp_pid"
rc=$?
out=$(cat "$SETL/out")
assert_exit "--until-settled: lookalike non-bot login wakes immediately" 0 "$rc"
assert_contains "--until-settled: prints lookalike comment" "$out" "COMMENT chatgpt-codex-connector-x #7893119090"
assert_not_contains "--until-settled: lookalike login did not wait for SETTLED" "$out" "SETTLED "

SETDEC="$TEST_TMPDIR/until-settled-threads-dec"
mkdir -p "$SETDEC"
echo 1 >"$SETDEC/threads"
echo in_progress >"$SETDEC/c"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETDEC/count" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C_FILE="$SETDEC/c" \
  STUB_THREADS_FILE="$SETDEC/threads" \
  STUB_THREADS_COUNT="$SETDEC/tcount" \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETDEC/out" 2>&1) &
mp_pid=$!
wait_count "$SETDEC/tcount" 1
echo 0 >"$SETDEC/threads"
wait_count "$SETDEC/tcount" 2
sleep 0.3
if kill -0 "$mp_pid" 2>/dev/null; then
  still_running=yes
else
  still_running=no
fi
assert_eq "--until-settled: resolving a thread (1->0) does not abort watch while c is pending" "yes" "$still_running"
echo completed >"$SETDEC/c"
wait "$mp_pid"
rc=$?
out=$(cat "$SETDEC/out")
assert_exit "--until-settled: exits 0 after thread resolution once c settles" 0 "$rc"
assert_contains "--until-settled: still prints REVIEW-THREADS unresolved=0" "$out" "REVIEW-THREADS unresolved=0"
assert_contains "--until-settled: reaches SETTLED after thread resolution" "$out" "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

SETMC="$TEST_TMPDIR/until-settled-conflict"
mkdir -p "$SETMC"
echo clean >"$SETMC/ms"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETMC/count" \
  STUB_THREADS_COUNT="$SETMC/tcount" \
  STUB_MERGEABLE_STATE_FILE="$SETMC/ms" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C=in_progress \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETMC/out" 2>&1) &
mp_pid=$!
wait_count "$SETMC/tcount" 1
echo dirty >"$SETMC/ms"
wait "$mp_pid"
rc=$?
out=$(cat "$SETMC/out")
assert_exit "--until-settled: merge conflict (dirty) wakes immediately" 0 "$rc"
assert_contains "--until-settled: emits MERGE-CONFLICT line" "$out" "MERGE-CONFLICT mergeable_state=dirty"
assert_not_contains "--until-settled: did not wait for SETTLED on merge conflict" "$out" "SETTLED "

SETMC0="$TEST_TMPDIR/until-settled-conflict-baseline"
mkdir -p "$SETMC0"
echo dirty >"$SETMC0/ms"
echo in_progress >"$SETMC0/c"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETMC0/count" \
  STUB_THREADS_COUNT="$SETMC0/tcount" \
  STUB_MERGEABLE_STATE_FILE="$SETMC0/ms" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C_FILE="$SETMC0/c" \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETMC0/out" 2>&1) &
mp_pid=$!
wait_count "$SETMC0/tcount" 1
echo unknown >"$SETMC0/ms"
wait_count "$SETMC0/count" 2
echo dirty >"$SETMC0/ms"
wait_count "$SETMC0/count" 3
sleep 0.3
if kill -0 "$mp_pid" 2>/dev/null; then
  still_running=yes
else
  still_running=no
fi
assert_eq "--until-settled: pre-existing dirty across unknown->dirty does not wake early" "yes" "$still_running"
echo completed >"$SETMC0/c"
wait "$mp_pid"
rc=$?
out=$(cat "$SETMC0/out")
assert_exit "--until-settled: exits 0 after pre-existing dirty once c settles" 0 "$rc"
assert_not_contains "--until-settled: no spurious MERGE-CONFLICT on pre-existing dirty" "$out" "MERGE-CONFLICT"
assert_contains "--until-settled: settles normally after pre-existing dirty" "$out" "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

out=$(MONITOR_POLL_SETTLE_POLLS=1 STUB_MERGE_AT=99 STUB_B=completed STUB_C=completed run_poll --no-events --until-settled)
assert_exit "--until-settled MONITOR_POLL_SETTLE_POLLS=1: exits 0" 0 "$?"
assert_eq "--until-settled MONITOR_POLL_SETTLE_POLLS=1: settles in 1 poll" "1" "$(cat "$TEST_TMPDIR/count")"

out=$(MONITOR_POLL_SETTLE_POLLS=0 STUB_MERGE_AT=99 STUB_B=completed STUB_C=completed run_poll --no-events --until-settled)
assert_exit "--until-settled MONITOR_POLL_SETTLE_POLLS=0: invalid value falls back cleanly" 0 "$?"
assert_eq "--until-settled MONITOR_POLL_SETTLE_POLLS=0: falls back to 2 polls" "2" "$(cat "$TEST_TMPDIR/count")"

out=$(MONITOR_POLL_SETTLE_POLLS=x STUB_MERGE_AT=99 STUB_B=completed STUB_C=completed run_poll --no-events --until-settled)
assert_exit "--until-settled MONITOR_POLL_SETTLE_POLLS=x: non-numeric falls back cleanly" 0 "$?"
assert_eq "--until-settled MONITOR_POLL_SETTLE_POLLS=x: falls back to 2 polls" "2" "$(cat "$TEST_TMPDIR/count")"

SETH="$TEST_TMPDIR/until-settled-head-reset"
mkdir -p "$SETH"
echo 1111111111111111111111111111111111111111 >"$SETH/sha"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETH/count" \
  STUB_THREADS_COUNT="$SETH/tcount" \
  STUB_HEAD_SHA_FILE="$SETH/sha" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C=completed \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETH/out" 2>&1) &
mp_pid=$!
wait_count "$SETH/tcount" 1
echo 2222222222222222222222222222222222222222 >"$SETH/sha"
wait "$mp_pid"
rc=$?
out=$(cat "$SETH/out")
assert_exit "--until-settled head SHA change: resets streak and settles on new head" 0 "$rc"
assert_eq "--until-settled head SHA change: took 3 polls (1 on old head + 2 on new head)" "3" "$(cat "$SETH/count")"
assert_contains "--until-settled head SHA change: prints SETTLED with new head SHA" "$out" \
  "SETTLED 2222222222222222222222222222222222222222 pass=3 fail=0"

SETEV="$TEST_TMPDIR/until-settled-events-confirm"
mkdir -p "$SETEV"
out=$(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETEV/count" \
  STUB_EV_MODE=silent \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C=completed \
  timeout 10 bash "$POLL" --pr 5 --safety-interval 60 --interval 1 --until-settled --checkout "$CHECKOUT" 2>&1)
assert_exit "--until-settled events mode: confirms settlement within INTERVAL rather than SAFETY_INTERVAL" 0 "$?"
assert_eq "--until-settled events mode: ran 2 polls" "2" "$(cat "$SETEV/count")"
assert_contains "--until-settled events mode: printed SETTLED summary" "$out" \
  "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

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
