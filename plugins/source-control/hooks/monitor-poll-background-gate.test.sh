#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$SCRIPT_DIR/monitor-poll-background-gate.sh"

FAILED=0
CASE_NUM=0
# shellcheck source=../scripts/test-helpers.sh
source "$SCRIPT_DIR/../scripts/test-helpers.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not available (the hook itself fails open without it)"

WATCH='bash "/p/skills/pull-request/scripts/monitor-poll.sh" --pr 12 --checkout "/w/repo" --cache-dir "/d/state/monitor-poll"'

RC=0
ERR=""
run() {
  local tool="$1" cmd="$2" background="$3" payload
  if [[ -n "$background" ]]; then
    payload=$(jq -n --arg tool "$tool" --arg cmd "$cmd" --argjson bg "$background" \
      '{session_id:"test",tool_name:$tool,tool_input:{command:$cmd,run_in_background:$bg}}')
  else
    payload=$(jq -n --arg tool "$tool" --arg cmd "$cmd" \
      '{session_id:"test",tool_name:$tool,tool_input:{command:$cmd}}')
  fi
  ERR=$(bash "$HOOK" <<<"$payload" 2>&1 >/dev/null)
  RC=$?
}

assert_allow() {
  run "$2" "$3" "$4"
  assert_exit "$1" 0 "$RC"
}

run Bash "$WATCH" true
assert_exit "a background watch with no --once blocks" 2 "$RC"
assert_contains "the message names the Monitor tool" "$ERR" "Monitor tool"
assert_contains "the message names the arming deadline" "$ERR" "timeout_ms: 1800000"
assert_contains "the message says to re-arm on the deadline notice" "$ERR" "re-arm it on the deadline notice"
assert_contains "the message cites monitor-auto-watch.md §3.0.1" "$ERR" "reference/monitor-auto-watch.md §3.0.1"
assert_contains "the message recommends --until-settled" "$ERR" "--until-settled"
assert_contains "the message names the --once escape" "$ERR" "add --once"

MONITOR_MD="$SCRIPT_DIR/../skills/pull-request/reference/monitor-auto-watch.md"
assert_contains "monitor-auto-watch.md arms the watch with the same deadline" "$(<"$MONITOR_MD")" "timeout_ms: 1800000"

run Bash "cd /w/repo && $WATCH --no-events" true
assert_exit "a compound command running the watch in the background blocks" 2 "$RC"

assert_allow "a background watch with --once passes" Bash "$WATCH --once" true
assert_allow "--once before the other flags passes" Bash \
  'bash "/p/skills/pull-request/scripts/monitor-poll.sh" --once --pr 12 --checkout .' true
assert_allow "a background watch with --until-settled passes" Bash "$WATCH --until-settled" true
assert_allow "--until-settled before the other flags passes" Bash \
  'bash "/p/skills/pull-request/scripts/monitor-poll.sh" --until-settled --pr 12 --checkout .' true
assert_allow "a background --snapshot run exits on its own and passes" Bash \
  "$WATCH --snapshot /s/snap" true
assert_allow "a background --verdict run exits on its own and passes" Bash "$WATCH --verdict" true

assert_allow "a foreground watch passes" Bash "$WATCH" false
assert_allow "a watch with no run_in_background field passes" Bash "$WATCH" ""
assert_allow "the Monitor tool shape passes" Monitor "$WATCH" ""
assert_allow "a Monitor payload carrying run_in_background still passes" Monitor "$WATCH" true

assert_allow "a background command that does not run monitor-poll.sh passes" Bash \
  "bash ./scripts/other-poll.sh --pr 12" true
assert_allow "a background command naming monitor-poll.sh.bak passes" Bash \
  "cp monitor-poll.sh.bak /tmp/x" true
assert_allow "a script whose name only ends in monitor-poll.sh passes" Bash \
  "bash my-monitor-poll.sh --pr 12" true

run Bash "$WATCH --oncefoo" true
assert_exit "--oncefoo is not the --once flag, so the watch still blocks" 2 "$RC"

run Bash "$WATCH --until-settledfoo" true
assert_exit "--until-settledfoo is not the --until-settled flag, so the watch still blocks" 2 "$RC"

assert_allow "--once just before a closing quote passes" Bash \
  "bash -c \"bash /p/monitor-poll.sh --pr 12 --once\"" true

run Bash "$WATCH" true
assert_exit "the kill switch's default leaves the gate on" 2 "$RC"
payload=$(jq -n --arg cmd "$WATCH" '{tool_name:"Bash",tool_input:{command:$cmd,run_in_background:true}}')
CLAUDE_PLUGIN_OPTION_MONITOR_POLL_BACKGROUND_GATE_ENABLED=false bash "$HOOK" <<<"$payload" >/dev/null 2>&1
assert_exit "disabled by the kill switch, a background watch passes" 0 "$?"

run Bash "$WATCH --once" true
assert_silent "an allowed call prints nothing" "$ERR"

[[ $FAILED -eq 0 ]] || exit 1
