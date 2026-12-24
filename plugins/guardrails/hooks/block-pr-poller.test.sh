#!/usr/bin/env bash

# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/.claude-plugin/plugin.json
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD_UNDER_TEST="$HOOK_DIR/block-pr-poller.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_BLOCK_PR_POLLER_ENABLED

REASON='BLOCKED: This loop polls a pull request and sleeps between reads, which spends the GitHub API budget. Watch a pull request with /source-control:pull-request monitor'
STALE_EVENT_REASON='an event older than the listener can arrive first, so skip events whose `time` is before it started'
EVENT_SET_REASON='pass the same `--event` list on every wait: each different event set opens another subscription, and each account has a limited number.'
NO_PREVIEW_REASON='If `gh event listen` fails with "not enabled for this account" (it needs the GitHub Event Streams preview), use `monitor-poll.sh --until-settled --no-events` (or for a single non-PR run, `gh run watch <run-id> --compact --exit-status -i 90 >/dev/null` followed by `gh run view <run-id> --json conclusion,jobs`).'
NL=$'\n'

bg() {
  jq -cn --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c,run_in_background:true}}'
}

assert_shared_notes() {
  assert_contains "$1: stale-event note" "$GUARD_ERR" "$STALE_EVENT_REASON"
  assert_contains "$1: event-set reason" "$GUARD_ERR" "$EVENT_SET_REASON"
  assert_contains "$1: no-preview fallback" "$GUARD_ERR" "$NO_PREVIEW_REASON"
}
deny() {
  local label="$1" via
  shift
  for via in direct dispatched; do
    guard_invoke --via "$via" "$@"
    assert_exit "$label ($via)" 2 "$GUARD_RC"
    assert_contains "$label ($via): reason" "$GUARD_ERR" "$REASON"
    assert_shared_notes "$label ($via)"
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
    assert_shared_notes "$label ($via)"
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

FULL_EVENTS="com.github.pull_request.review.submitted.v1,com.github.pull_request.state.changed.v1,com.github.pull_request.head.changed.v1,com.github.pull_request.merge_conflict.v1,com.github.pull_request.check_suite.status.changed.v1,com.github.pull_request.comment.created.v1"
assert_eq "block-pr-poller shares GH_PR_EVENT_TYPES SSOT with gh.sh" "$FULL_EVENTS" "$(env -u SOURCE_CONTROL_PR_EVENT_TYPES bash -c 'source "$1"; printf "%s" "$GH_PR_EVENT_TYPES"' _ "$HOOK_DIR/gh.sh")"
allow_monitor "gh event listen with the full event set" "gh event listen --resource https://github.com/o/r/pull/7 --follow --event $FULL_EVENTS"
allow_bg "gh event listen with the full set as repeated flags" "gh event listen --resource https://github.com/o/r/pull/7 $(printf -- '--event %s ' ${FULL_EVENTS//,/ })"
allow_monitor "event loop with no sleep" "while gh event listen --resource https://github.com/o/r/pull/7 --event $FULL_EVENTS; do gh pr checks 7; done"
STALE_SKIP_CMD="since=\$(date -u +%Y-%m-%dT%H:%M:%S); while ev=\$(gh event listen --resource https://github.com/o/r/pull/7 --event $FULL_EVENTS); do [[ -n \"\$ev\" ]] || break; jq -e --arg since \"\$since\" '(.time // \$since) >= \$since' <<<\"\$ev\" >/dev/null && { printf '%s\\n' \"\$ev\"; break; }; done"
allow_monitor "the stale-event-skipping wait from PRP_EVENTS_HINT" "$STALE_SKIP_CMD"
allow_bg "the stale-event-skipping wait from PRP_EVENTS_HINT" "$STALE_SKIP_CMD"
STALE_BIN="$TEST_TMPDIR/stale-bin"
mkdir -p "$STALE_BIN"
cat >"$STALE_BIN/gh" <<'EOF'
#!/usr/bin/env bash
count_file="${STALE_COUNT_FILE:?}"
n=$(cat "$count_file" 2>/dev/null || echo 0)
n=$((n + 1))
printf '%s\n' "$n" >"$count_file"
case "$n" in
  1) printf '{"id":"old-1","time":"2000-01-01T00:00:00.123Z"}\n' ;;
  2) printf '{"id":"old-2","time":"2000-01-01T00:00:01Z"}\n' ;;
  *) printf '{"id":"fresh-3","time":"2099-01-01T00:00:00.456Z"}\n' ;;
esac
EOF
chmod +x "$STALE_BIN/gh"
stale_out=$(PATH="$STALE_BIN:$PATH" STALE_COUNT_FILE="$TEST_TMPDIR/stale.count" bash -c "$STALE_SKIP_CMD")
assert_eq "the stale-event-skipping wait skips older events and prints the first fresh one" '{"id":"fresh-3","time":"2099-01-01T00:00:00.456Z"}' "$stale_out"
assert_eq "the stale-event-skipping wait stopped after the first fresh event" "3" "$(cat "$TEST_TMPDIR/stale.count")"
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
allow_bg "the no-preview fallback it names" 'gh run watch 123 -i 90 --exit-status'

pre() {
  jq -cn --arg c "$1" --argjson b "${2:-false}" '{hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:{command:$c,run_in_background:$b,description:"listen"}}'
}
LISTEN_URL='https://github.com/o/r/pull/7'
STATE_EVENT='com.github.pull_request.state.changed.v1'
REWRITE_CTX="guardrails replaced this gh event listen's --event list with the full set the pull-request monitor uses"
listen_rewrite() {
  local label="$1" command="$2" want="$3" bg="${4:-false}" via
  local -a fields
  shift 4 2>/dev/null || shift $#
  for via in direct dispatched; do
    guard_invoke --via "$via" --payload "$(pre "$command" "$bg")" "$@"
    assert_exit "$label ($via): rewritten, not refused" 0 "$GUARD_RC" "$GUARD_ERR"
    mapfile -t fields < <(jq -rs 'length, (.[0].hookSpecificOutput
      | .updatedInput.command, (.updatedInput | "\(.run_in_background) \(.description)"), .permissionDecision)' <<<"$GUARD_OUT")
    assert_eq "$label ($via): one JSON document" "1" "${fields[0]-}"
    assert_eq "$label ($via): the command carries the full set" "$want" "${fields[1]-}"
    assert_eq "$label ($via): the other input fields are carried" "$bg listen" "${fields[2]-}"
    assert_eq "$label ($via): no permissionDecision" "null" "${fields[3]-}"
    assert_contains "$label ($via): tells Claude what changed" "$GUARD_OUT" "$REWRITE_CTX"
    assert_absent "$label ($via): no refusal field" "$GUARD_OUT" "_guardrailsRewriteRefusal"
    assert_silent "$label ($via): nothing on stderr" "$GUARD_ERR"
  done
}
listen_refuse() {
  local label="$1" via
  shift
  for via in direct dispatched; do
    guard_invoke --via "$via" "$@"
    assert_exit "$label ($via)" 2 "$GUARD_RC"
    assert_contains "$label ($via): reason" "$GUARD_ERR" "$LISTEN_REASON"
    assert_absent "$label ($via): no rewrite" "$GUARD_OUT" "updatedInput"
  done
}

listen_rewrite "one partial --event list" "gh event listen --resource $LISTEN_URL --event $STATE_EVENT" \
  "gh event listen --resource $LISTEN_URL --event $FULL_EVENTS"
listen_rewrite "one partial --event= list" "gh event listen --resource $LISTEN_URL --event=$STATE_EVENT,com.github.pull_request.head.changed.v1 --timeout 60m" \
  "gh event listen --resource $LISTEN_URL --event=$FULL_EVENTS --timeout 60m" true
listen_rewrite "one quoted partial --event list" "gh event listen --event '$STATE_EVENT' --resource $LISTEN_URL" \
  "gh event listen --event $FULL_EVENTS --resource $LISTEN_URL"
listen_rewrite "an override event set is the one written" "gh event listen --resource $LISTEN_URL --event com.github.pull_request.review.submitted.v1" \
  "gh event listen --resource $LISTEN_URL --event $STATE_EVENT,com.github.pull_request.head.changed.v1" false \
  -- "SOURCE_CONTROL_PR_EVENT_TYPES=$STATE_EVENT,com.github.pull_request.head.changed.v1"
listen_refuse "two --event tokens: refused" --payload "$(pre "gh event listen --resource $LISTEN_URL --event $STATE_EVENT --event com.github.pull_request.head.changed.v1")"
listen_refuse "no --event token: refused" --payload "$(pre "gh event listen --resource $LISTEN_URL --timeout 60m")"
listen_refuse "an --event list from a variable: refused" --payload "$(pre "gh event listen --resource $LISTEN_URL --event \"\$EVENTS\"")"
listen_refuse "an event name outside the set elsewhere in the command: refused" --payload "$(pre "gh event listen --resource $LISTEN_URL --event $STATE_EVENT | grep -v com.github.pull_request.closed.v1")"
listen_refuse "two listens: refused" --payload "$(pre "gh event listen --resource $LISTEN_URL --event $STATE_EVENT; gh event listen --resource $LISTEN_URL")"
listen_refuse "a Monitor listen stays refused" --payload "$(jq -cn --arg c "gh event listen --resource $LISTEN_URL --event $STATE_EVENT" '{hook_event_name:"PreToolUse",tool_name:"Monitor",tool_input:{command:$c}}')"
listen_refuse "an injected skill command stays refused, since any updatedInput blocks there" --payload "$(jq -cn --arg c "gh event listen --resource $LISTEN_URL --event $STATE_EVENT" '{hook_event_name:"PreSkillShellCommand",tool_name:"Bash",tool_input:{command:$c}}')"
listen_refuse "an event set override that is not a plain list: refused" --payload "$(pre "gh event listen --resource $LISTEN_URL --event $STATE_EVENT")" \
  -- 'SOURCE_CONTROL_PR_EVENT_TYPES=com.github.pull_request.state.changed.v1;rm x'
listen_refuse "an event set override split across lines: refused, so the rewrite cannot put a second line in the command" --payload "$(pre "gh event listen --resource $LISTEN_URL --event $STATE_EVENT")" \
  -- "SOURCE_CONTROL_PR_EVENT_TYPES=$STATE_EVENT${NL}com.github.pull_request.review.submitted.v1"
listen_refuse "an --event token on a command after the listen: refused" --payload "$(pre "gh event listen --resource $LISTEN_URL && foo --event $STATE_EVENT")"
listen_refuse "an --event token in an earlier command's quoted text: refused" --payload "$(pre "echo \"--event $STATE_EVENT\"; gh event listen --resource $LISTEN_URL")"
listen_refuse "an --event word inside an earlier command's quoted text: refused" --payload "$(pre "echo \"x --event $STATE_EVENT y\"; gh event listen --resource $LISTEN_URL")"
listen_refuse "an --event token on the next line: refused" --payload "$(pre "gh event listen --resource $LISTEN_URL${NL}--event $STATE_EVENT")"
listen_refuse "a listen inside an echoed string: refused" --payload "$(pre "echo \"gh event listen --resource $LISTEN_URL --event $STATE_EVENT --timeout 1m\"")"
listen_refuse "a listen after a separator inside a quoted string: refused" --payload "$(pre "echo \"a; gh event listen --resource $LISTEN_URL --event $STATE_EVENT --timeout 1m\"")"
listen_refuse "a listen after a comment marker: refused" --payload "$(pre "true # x; gh event listen --resource $LISTEN_URL --event $STATE_EVENT")"
listen_refuse "a listen inside a heredoc body: refused" --payload "$(pre "cat <<EOF${NL}gh event listen --resource $LISTEN_URL --event $STATE_EVENT${NL}EOF")"
listen_refuse "a line continuation before --event: refused" --payload "$(pre "gh event listen --resource $LISTEN_URL \\${NL}  --event $STATE_EVENT")"
listen_refuse "a quoted argument before --event: refused" --payload "$(pre "gh event listen --resource \"$LISTEN_URL\" --event $STATE_EVENT")"
listen_refuse "a listen on a resource that is not a pull request, with a pull URL elsewhere: refused" --payload "$(pre "gh event listen --resource https://github.com/o/r/issues/7 --event $STATE_EVENT; echo $LISTEN_URL")"
listen_rewrite "a listen after another command" "cd /tmp && gh event listen --resource $LISTEN_URL --event $STATE_EVENT --timeout 30m" \
  "cd /tmp && gh event listen --resource $LISTEN_URL --event $FULL_EVENTS --timeout 30m"
listen_rewrite "a listen before a command with quoted text" "gh event listen --resource $LISTEN_URL --event $STATE_EVENT; gh pr view 7 --json state --jq '.state'" \
  "gh event listen --resource $LISTEN_URL --event $FULL_EVENTS; gh pr view 7 --json state --jq '.state'"
for via in direct dispatched; do
  guard_invoke --via "$via" --payload "$(pre "gh event listen --resource $LISTEN_URL --event $STATE_EVENT --timeout 1m; while true; do gh pr checks 7; sleep 30; done" true)"
  assert_exit "a partial listen beside a sleep-poll loop: the loop is still refused ($via)" 2 "$GUARD_RC"
  assert_contains "a partial listen beside a sleep-poll loop: the loop's reason ($via)" "$GUARD_ERR" "$REASON"
done
expect_both "a partial listen beside a fast gh run watch: still refused" 2 \
  --payload "$(pre "gh event listen --resource $LISTEN_URL --event $STATE_EVENT; gh run watch 1")"

CO_NOTICE="$TEST_TMPDIR/co-notice.sh"
printf '%s\n' '#!/usr/bin/env bash' "source \"$HOOK_DIR/hook-output.sh\"" \
  'hook::emit_channels PreToolUse "a co-row notice" "a co-row system message"' 'exit 0' >"$CO_NOTICE"
guard_invoke --via dispatched --hook "$CO_NOTICE" --also "$GUARD_UNDER_TEST" --payload "$(pre "gh event listen --resource $LISTEN_URL --event $STATE_EVENT")"
if ((GUARD_RC == 0)); then
  assert_eq "beside a co-row notice: the run carries the rewrite" "gh event listen --resource $LISTEN_URL --event $FULL_EVENTS" \
    "$(jq -r '.hookSpecificOutput.updatedInput.command // empty' <<<"$GUARD_OUT")"
  assert_contains "beside a co-row notice: the notice is kept" "$GUARD_OUT" "a co-row notice"
  assert_contains "beside a co-row notice: the system message is kept" "$GUARD_OUT" "a co-row system message"
else
  assert_exit "beside a co-row notice: refused" 2 "$GUARD_RC"
fi

CHECKS_WATCH_REASON='BLOCKED: `gh pr checks --watch` re-reads every check every 10 seconds'
RUN_WATCH_REASON='BLOCKED: `gh run watch` re-reads the run every 3 seconds unless `-i` (`--interval`) sets 90 or more'
deny_watch_in() {
  local reason="$1" label="$2" command="$3" source via
  local -a input
  for source in "Bash background" Bash Monitor; do
    input=(--tool "$source" --command "$command")
    [[ "$source" != "Bash background" ]] || input=(--payload "$(bg "$command")")
    for via in direct dispatched; do
      guard_invoke --via "$via" "${input[@]}"
      assert_exit "$label ($source, $via)" 2 "$GUARD_RC"
      assert_contains "$label ($via): reason" "$GUARD_ERR" "$reason"
      assert_contains "$label ($via): names the monitor or event listen" "$GUARD_ERR" "/source-control:pull-request monitor"
      assert_contains "$label ($via): names the full event set" "$GUARD_ERR" "com.github.pull_request.check_suite.status.changed.v1"
      assert_contains "$label ($via): recommends compact redirected run watch or monitor-poll" "$GUARD_ERR" "--compact --exit-status -i 90 >/dev/null"
    done
  done
}
deny_checks_watch() { deny_watch_in "$CHECKS_WATCH_REASON" "$@"; }
deny_run_watch() { deny_watch_in "$RUN_WATCH_REASON" "$@"; }
allow_watch() {
  allow_bg "$1" "$2"
  allow_monitor "$1" "$2"
  expect_both "$1 (foreground Bash)" 0 --command "$2"
}

deny_checks_watch "gh pr checks --watch" 'gh pr checks 7 --watch'
deny_checks_watch "gh pr checks --watch with a long interval" 'gh pr checks 7 -R o/r --watch -i 300'
deny_checks_watch "gh pr checks --watch=true" 'gh pr checks 7 --watch=true'
deny_checks_watch "gh pr checks --watch after a push" 'git push && gh pr checks --watch --fail-fast'
deny_checks_watch "gh pr checks --watch by path with an env prefix" 'GH_PAGER= /usr/bin/gh pr checks --watch'
allow_watch "gh pr checks --watch=false" 'gh pr checks 7 --watch=false'
allow_watch "gh pr checks without --watch" 'gh pr checks 7 --json name,bucket'
allow_watch "gh pr checks --watch inside a commit message" 'git commit -m "docs: never run gh pr checks --watch"'
allow_watch "gh pr checks --watch printed by echo" 'echo gh pr checks --watch'

deny_run_watch "gh run watch at the default interval" 'gh run watch 123 --exit-status'
deny_run_watch "gh run watch with no run id" 'gh run watch'
deny_run_watch "gh run watch -i below the floor" 'gh run watch 123 -i 30 --exit-status'
deny_run_watch "gh run watch --interval= below the floor" 'gh run watch 123 --interval=60'
deny_run_watch "gh run watch -i from a variable" 'gh run watch 123 -i "$N"'
deny_run_watch "gh run watch where a later -i lowers it" 'gh run watch 123 -i 120 -i 5'
allow_watch "gh run watch -i 90" 'gh run watch 123 -i 90 --exit-status'
allow_watch "gh run watch --interval 120" 'gh run watch 123 --interval 120 --compact'
allow_watch "gh run watch --interval=90" 'gh run watch 123 --interval=90'
allow_watch "gh run watch -i90" 'gh run watch 123 -i90 -R o/r'
allow_watch "gh run watch -i=600" 'gh run watch 123 -i=600'
allow_watch "gh run watch named in a quoted search" 'git grep -n "gh run watch" -- docs'
deny_checks_watch "gh pr checks --watch with -R before the subcommand" 'gh -R o/r pr checks 7 --watch'
deny_checks_watch "gh pr checks --watch with -R between pr and checks" 'gh pr -R o/r checks 7 --watch'
deny_checks_watch "gh pr checks --watch with --repo= before the subcommand" 'gh --repo=o/r pr checks 7 --watch'
deny_run_watch "gh run watch with -R before the subcommand" 'gh -R o/r run watch 123'
deny_run_watch "gh run watch with --repo between run and watch" 'gh run --repo o/r watch 123 -i 30'
deny_run_watch "gh run watch with -Ro/r before the subcommand" 'gh -Ro/r run watch 123'
allow_watch "gh run watch with -R before the subcommand and -i 90" 'gh -R o/r run watch 123 -i 90'
allow_watch "gh run watch --help" 'gh run watch --help'
allow_watch "gh run watch -h" 'gh run watch -h'
allow_watch "gh pr checks --help" 'gh pr checks --watch --help'
deny_run_watch "gh run watch with --help after --" 'gh run watch 123 -- --help'
expect_both "gh pr checks --watch from the PowerShell tool" 0 --tool PowerShell --command 'gh pr checks 7 --watch'
expect_both "kill switch off: gh pr checks --watch allowed" 0 --payload "$(bg 'gh pr checks 7 --watch')" \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_PR_POLLER_ENABLED=false
allow_monitor "loop with no gh call" 'while true; do tail -n 1 build.log; sleep 5; done'
allow_bg "loop with no gh call" 'until test -f done.flag; do sleep 1; done'
allow_monitor "loop over an unrelated gh read" 'while true; do gh run list -L 1; sleep 60; done'
allow_monitor "loop over an unrelated gh api path" 'while true; do gh api rate_limit; sleep 60; done'
allow_bg "single non-looping gh call" 'sleep 30; gh pr checks 7'
allow_bg "for over a literal list" 'for pr in 7 8 9; do gh pr view "$pr"; sleep 1; done'
deny "foreground Bash while loop" --command "$CHECKS"
deny "foreground Bash while gh pr view loop" --command 'while true; do gh pr view 7 -R o/r --json state; sleep 60; done'
deny "foreground Bash for seq loop" --command 'for i in $(seq 58); do gh pr checks 7 -R o/r; sleep 10; done'
deny "foreground Bash brace-range loop" --command 'for i in {1..30}; do gh pr view 7 -R o/r; sleep 10; done'
deny "foreground Bash arithmetic for loop" --command 'for ((i=0; i<30; i++)); do gh pr view 7 -R o/r; sleep 10; done'
expect_both "foreground Bash single gh pr view (no loop)" 0 --command 'gh pr view 7 -R o/r --json state'
expect_both "foreground Bash for over a literal list" 0 --command 'for pr in 7 8 9; do gh pr view "$pr"; sleep 1; done'
expect_both "foreground Bash finite batch for over gh pr list" 0 \
  --command 'for pr in $(gh pr list --json number -q ".[].number"); do gh pr view "$pr"; sleep 1; done'
expect_both "foreground Bash finite batch for over quoted gh pr list" 0 \
  --command 'for pr in "$(gh pr list --json number -q ".[].number")"; do gh pr view "$pr"; sleep 1; done'
expect_both "foreground Bash finite batch for over array expansion" 0 \
  --command 'for pr in "${prs[@]}"; do gh pr view "$pr"; sleep 1; done'
expect_both "foreground Bash finite batch for over variable expansion" 0 \
  --command 'for pr in $PRS; do gh pr view "$pr"; sleep 1; done'
expect_both "foreground Bash finite batch while read loop" 0 \
  --command 'while IFS= read -r pr; do gh pr view "$pr"; sleep 1; done <<< "$prs"'
expect_both "foreground Bash finite batch while read with quoted space IFS" 0 \
  --command "while IFS=' ' read -r n t; do gh pr view \"\$n\"; sleep 1; done < f"
expect_both "foreground Bash one-shot gh pr view with until in comment" 0 \
  --command 'sleep 30; gh pr view 7 --json state # wait until checks finish'
deny "foreground Bash nested while read inside while true poll" \
  --command 'while true; do gh pr checks 7 | while read -r l; do echo "$l"; done; sleep 60; done'
deny "foreground Bash finite while read beside for seq poll" \
  --command 'while read -r l; do echo "$l"; done < f; for i in $(seq 60); do gh pr checks 7; sleep 10; done'
deny "foreground Bash poll after a loop over a fixed list" \
  --command 'for i in 1 2 3; do echo "$i"; done; for i in $(seq 60); do gh pr checks 7; sleep 10; done'
deny_bg "poll after a loop over a fixed list" 'for i in a b; do echo "$i"; done; for i in $(seq 60); do gh pr checks 7; sleep 10; done'
FIXED_LIST='for i in 1 2 3; do sleep 180; done; gh pr checks 1 -R o/r'
for payload in "$(jq -cn --arg c "$FIXED_LIST" '{tool_name:"Bash",tool_input:{command:$c}}')" "$(bg "$FIXED_LIST")"; do
  for via in direct dispatched; do
    guard_invoke --via "$via" --payload "$payload"
    assert_eq "loop over a fixed list gets a verdict ($via)" "0 " "$GUARD_RC $GUARD_ERR"
  done
done
deny "foreground Bash nested while true after for do" \
  --command 'for pr in 7 8; do while true; do gh pr checks $pr; sleep 60; done; done'
deny "foreground Bash until after if then" \
  --command 'if true; then until gh pr checks 7; do sleep 30; done; fi'
deny "foreground Bash loop inside bash -c" \
  --command "bash -c 'while true; do gh pr checks 7; sleep 60; done'"
deny "foreground Bash real poll loop containing a heredoc" \
  --command $'while true; do gh pr checks 7; cat <<\'EOF\'\nhi\nEOF\nsleep 60; done'
for via in direct dispatched; do
  guard_invoke --via "$via" --command $'cat > poll.sh <<\'EOF\'\nwhile true; do\n  gh pr checks 7\n  sleep 60\ndone\nEOF'
  assert_exit "foreground Bash cat heredoc writing a poll script passes ($via)" 0 "$GUARD_RC"
  assert_eq "foreground Bash cat heredoc writing a poll script produces no stdout ($via)" "" "$GUARD_OUT"
  assert_eq "foreground Bash cat heredoc writing a poll script produces no stderr ($via)" "" "$GUARD_ERR"
done
expect_both "PowerShell tool" 0 --tool PowerShell --command "$CHECKS"

expect_both "kill switch off: allowed" 0 --tool Monitor --command "$CHECKS" \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_PR_POLLER_ENABLED=false

for matcher in 'Bash|PowerShell' 'Monitor'; do
  row=$(jq -r --arg m "$matcher" '.hooks.PreToolUse[] | select(.matcher == $m) | .hooks[] | ([.command // ""] + (.args // [])) | map(tostring) | join(" ")' "$HOOK_DIR/hooks.json")
  assert_contains "hooks.json runs the guard on the $matcher row" "$row" " block-pr-poller.sh"
done
assert_eq "the Bash|PowerShell row, which carries the --event rewrite, blocks when the hook fails" "block" \
  "$(jq -r '.hooks.PreToolUse[] | select(.matcher == "Bash|PowerShell") | .hooks[].onFailure' "$HOOK_DIR/hooks.json")"
assert_eq "plugin.json declares the kill switch, default on" "true" \
  "$(jq -r '.userConfig.block_pr_poller_enabled.default' "$HOOK_DIR/../.claude-plugin/plugin.json")"

report
