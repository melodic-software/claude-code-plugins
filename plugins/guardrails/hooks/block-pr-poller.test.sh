#!/usr/bin/env bash

# shellcheck disable=SC2016  # command strings are literal test input, never expanded here
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/.claude-plugin/plugin.json
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD_UNDER_TEST="$HOOK_DIR/block-pr-poller.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_BLOCK_PR_POLLER_ENABLED

REASON='BLOCKED: This loop polls a pull request and sleeps between reads, which spends the GitHub API budget. Watch a pull request with /source-control:pull-request monitor'
EVENT_SET_REASON='pass the same `--event` list on every wait: each different event set opens another subscription, and each account has a limited number.'
NO_PREVIEW_REASON='If `gh event listen` fails with "not enabled for this account" (it needs the GitHub Event Streams preview), run `gh run watch <run-id> --exit-status` in the background instead and read the checks, labels and review threads once when it ends.'
NL=$'\n'

bg() {
  jq -cn --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c,run_in_background:true}}'
}

deny() {
  local label="$1" via
  shift
  for via in direct dispatched; do
    guard_invoke --via "$via" "$@"
    assert_exit "$label ($via)" 2 "$GUARD_RC"
    assert_contains "$label ($via): reason" "$GUARD_ERR" "$REASON"
    assert_contains "$label ($via): event-set reason" "$GUARD_ERR" "$EVENT_SET_REASON"
    assert_contains "$label ($via): no-preview fallback" "$GUARD_ERR" "$NO_PREVIEW_REASON"
  done
}
deny_monitor() { deny "$1 (Monitor)" --tool Monitor --command "$2"; }
LISTEN_REASON='does not pass the full event set, so it sleeps through a check finishing, a hold label clearing or a new push'
deny_listen() {
  local label="$1" via
  shift
  for via in direct dispatched; do
    guard_invoke --via "$via" "$@"
    assert_exit "$label ($via)" 2 "$GUARD_RC"
    assert_contains "$label ($via): reason" "$GUARD_ERR" "$LISTEN_REASON"
    assert_contains "$label ($via): names the check-suite event" "$GUARD_ERR" "com.github.pull_request.check_suite.status.changed.v1"
    assert_contains "$label ($via): event-set reason" "$GUARD_ERR" "$EVENT_SET_REASON"
    assert_contains "$label ($via): no-preview fallback" "$GUARD_ERR" "$NO_PREVIEW_REASON"
  done
}
deny_bg() { deny "$1 (background Bash)" --payload "$(bg "$2")"; }

allow_monitor() { expect_both "$1 (Monitor)" 0 --tool Monitor --command "$2"; }
allow_bg() { expect_both "$1 (background Bash)" 0 --payload "$(bg "$2")"; }

ARTIFACTS='while true; do gh api -X GET repos/o/r/actions/artifacts --jq ".artifacts[0].name"; gh pr view 7 -R o/r --json state,mergeStateStatus; sleep 90; done'
KILL_LOOP='while kill -0 "$pid" 2>/dev/null; do gh pr view 7 -R o/r --json statusCheckRollup; sleep 15; done'
CHECKS='while true; do gh pr checks 7 -R o/r; sleep 60; done'
UNTIL='until gh pr view 7 --json state --jq .state | grep -q MERGED; do sleep 30; done'

deny_monitor "artifacts and pr view poll" "$ARTIFACTS"
deny_bg "artifacts and pr view poll" "$ARTIFACTS"
deny_monitor "kill -0 loop around gh pr view" "$KILL_LOOP"
deny_bg "kill -0 loop around gh pr view" "$KILL_LOOP"
deny_monitor "gh pr checks loop" "$CHECKS"
deny_bg "gh pr checks loop" "$CHECKS"
deny_monitor "until loop" "$UNTIL"
deny_bg "until loop" "$UNTIL"
deny_monitor "gh pr status loop on a later line" "echo start${NL}while :; do${NL}  gh pr status${NL}  sleep 45${NL}done"
deny_monitor "check-runs poll" 'while true; do gh api repos/o/r/commits/abc123/check-runs; sleep 30; done'
deny_monitor "combined status poll" 'while true; do gh api "repos/o/r/commits/main/status"; sleep 30; done'
deny_monitor "issue comments poll" 'while true; do gh api "repos/o/r/issues/7/comments?since=$last"; sleep 30; done'
deny_monitor "pulls poll" 'while true; do gh api repos/o/r/pulls/7/reviews; sleep 30; done'
deny_monitor "for over a seq range" 'for i in $(seq 1 60); do gh pr checks 7; sleep 30; done'
deny_monitor "for over a brace range" 'for i in {1..60}; do gh pr checks 7; sleep 30; done'
deny_monitor "C-style for" 'for ((i = 0; i < 60; i++)); do gh pr view 7; sleep 30; done'
deny_monitor "loop inside bash -c" "bash -c 'while true; do gh pr checks 7; sleep 60; done'"

allow_monitor "the monitor skill's poll script" 'bash "/plugins/source-control/skills/pull-request/scripts/monitor-poll.sh" --pr 7 --checkout "/repo"'
allow_bg "the monitor skill's poll script" 'bash "/plugins/source-control/skills/pull-request/scripts/monitor-poll.sh" --pr 7 --repo o/r --interval 60'
READY_WAIT='PR_TREE=$(bash "/plugins/source-control/skills/pull-request/scripts/pr-worktree.sh" --pr "$PR_NUMBER" --dir "/repo") || exit 1
HEAD_SHA=$(git -C "$PR_TREE" rev-parse HEAD) || exit 1
HEAD_MATCH=0
bash "/plugins/source-control/skills/pull-request/scripts/ready-wait.sh" head --pr "$PR_NUMBER" --sha "$HEAD_SHA" && HEAD_MATCH=1
if [ "$HEAD_SHA" != "$HEAD_BEFORE" ]; then
  FOUND=0
  bash "/plugins/source-control/skills/pull-request/scripts/ready-wait.sh" push-runs --sha "$HEAD_SHA" && FOUND=1
fi
printf '\''%s\n'\'' "PR_TREE=$PR_TREE" "HEAD_SHA=$HEAD_SHA" "HEAD_MATCH=$HEAD_MATCH" "FOUND=${FOUND:-skipped}"'
READY_FLIP='RUNS_BEFORE=$(gh run list --commit "$HEAD_SHA" --event pull_request -L 100 --json databaseId -q '\''map(.databaseId)'\'') || RUNS_BEFORE='\''[]'\''
[ "$HEAD_MATCH" = 1 ] &&
  [ "$(gh pr view "$PR_NUMBER" --json headRefOid -q '\''.headRefOid'\'')" = "$HEAD_SHA" ] &&
  bash "/plugins/source-control/skills/pull-request/scripts/verify-gate.sh" check --head "$HEAD_SHA" --dir "$PR_TREE" &&
  gh pr ready "$PR_NUMBER" -R "$REPO"
FLIP=$?
echo "FLIP=$FLIP"
ready_run_seen() {
  bash "/plugins/source-control/skills/pull-request/scripts/ready-wait.sh" ready-run --sha "$HEAD_SHA" --before "$RUNS_BEFORE"
}
[ "$FLIP" = 0 ] && [ "${FOUND:-skipped}" != 0 ] && ready_run_seen'
READY_LEFT='bash "/plugins/source-control/skills/pull-request/scripts/ready-wait.sh" head-left --pr 7 --sha "$DECISION_HEAD"'
allow_ready() {
  allow_monitor "pull-request ready's $1 command" "$2"
  allow_bg "pull-request ready's $1 command" "$2"
}
allow_ready READY_WAIT "$READY_WAIT"
allow_ready READY_FLIP "$READY_FLIP"
allow_ready READY_LEFT "$READY_LEFT"

FULL_EVENTS="com.github.pull_request.review.submitted.v1,com.github.pull_request.state.changed.v1,com.github.pull_request.head.changed.v1,com.github.pull_request.merge_conflict.v1,com.github.pull_request.check_suite.status.changed.v1"
allow_monitor "gh event listen with the full event set" "gh event listen --resource https://github.com/o/r/pull/7 --follow --event $FULL_EVENTS"
allow_bg "gh event listen with the full set as repeated flags" "gh event listen --resource https://github.com/o/r/pull/7 $(printf -- '--event %s ' ${FULL_EVENTS//,/ })"
allow_monitor "event loop with no sleep" "while gh event listen --resource https://github.com/o/r/pull/7 --event $FULL_EVENTS; do gh pr checks 7; done"
deny_listen "gh event listen missing the check-suite event (Monitor)" --tool Monitor --command 'gh event listen --resource https://github.com/o/r/pull/7 --event com.github.pull_request.review.submitted.v1,com.github.pull_request.state.changed.v1'
deny_listen "gh event listen missing the check-suite event (background Bash)" --payload "$(bg 'gh event listen --resource https://github.com/o/r/pull/7 --event com.github.pull_request.review.submitted.v1 --event com.github.pull_request.state.changed.v1')"
deny_listen "gh event listen with no event list (background Bash)" --payload "$(bg 'gh event listen --resource https://github.com/o/r/pull/7 --timeout 60m')"
expect_both "foreground gh event listen missing the check-suite event" 2 \
  --command 'gh event listen --resource https://github.com/o/r/pull/7 --event com.github.pull_request.review.submitted.v1'
allow_bg "gh event listen on the shared event-set variable" 'gh event listen --resource https://github.com/o/r/pull/7 --event "$GH_PR_EVENT_TYPES"'
deny_monitor "full-set listen beside a sleep-poll loop" "while true; do gh event listen --resource https://github.com/o/r/pull/7 --event $FULL_EVENTS --timeout 1m; gh pr checks 7; sleep 30; done"
deny "poll loop whose description mentions a listen (background Bash)" --payload "$(jq -cn --arg c 'while true; do gh pr checks 7; sleep 30; done' '{tool_name:"Bash",tool_input:{command:$c,run_in_background:true,description:"gh event listen on https://github.com/o/r/pull/7"}}')"
expect_both "an override event set is the one required" 0 --tool Monitor \
  --command 'gh event listen --resource https://github.com/o/r/pull/7 --event com.github.pull_request.state.changed.v1' \
  -- SOURCE_CONTROL_PR_EVENT_TYPES=com.github.pull_request.state.changed.v1
deny_monitor "poll loop that only echoes a listen command" 'while true; do echo "next: event listen on https://github.com/o/r/pull/7"; gh pr checks 7; sleep 30; done'
allow_bg "gh event listen on a resource that is not a pull request" 'gh event listen --resource https://github.com/o/r/issues/7 --event com.github.issue.closed.v1'
allow_bg "the no-preview fallback it names" 'gh run watch 123 --exit-status'
allow_monitor "loop with no gh call" 'while true; do tail -n 1 build.log; sleep 5; done'
allow_bg "loop with no gh call" 'until test -f done.flag; do sleep 1; done'
allow_monitor "loop over an unrelated gh read" 'while true; do gh run list -L 1; sleep 60; done'
allow_monitor "loop over an unrelated gh api path" 'while true; do gh api rate_limit; sleep 60; done'
allow_bg "single non-looping gh call" 'sleep 30; gh pr checks 7'
allow_bg "for over a literal list" 'for pr in 7 8 9; do gh pr view "$pr"; sleep 1; done'
expect_both "foreground Bash" 0 --command "$CHECKS"
expect_both "PowerShell tool" 0 --tool PowerShell --command "$CHECKS"

expect_both "kill switch off: allowed" 0 --tool Monitor --command "$CHECKS" \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_PR_POLLER_ENABLED=false

for matcher in 'Bash|PowerShell' 'Monitor'; do
  row=$(jq -r --arg m "$matcher" '.hooks.PreToolUse[] | select(.matcher == $m) | .hooks[].args | map(tostring) | join(" ")' "$HOOK_DIR/hooks.json")
  assert_contains "hooks.json runs the guard on the $matcher row" "$row" " block-pr-poller.sh"
done
assert_eq "plugin.json declares the kill switch, default on" "true" \
  "$(jq -r '.userConfig.block_pr_poller_enabled.default' "$HOOK_DIR/../.claude-plugin/plugin.json")"

report
