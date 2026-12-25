#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/block-pr-poller.sh plugins/guardrails/hooks/block-foreground-wait.sh plugins/guardrails/hooks/hooks.json
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${TEST_TMPDIR:?}"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
while IFS= read -r name; do unset "$name"; done < <(compgen -e | grep -E '^(CLAUDE_PLUGIN_OPTION_BLOCK_|CLAUDE_CODE_DISABLE_)')

POLLER="$HOOK_DIR/block-pr-poller.sh"
FOREGROUND="$HOOK_DIR/block-foreground-wait.sh"
MERGE_WAIT='[ "$(gh pr view 5 -R o/r --json state --jq .state)" = MERGED ]'
STATE_EVENT=com.github.pull_request.state.changed.v1
LISTEN="gh event listen --resource https://github.com/o/r/pull/5 --event $STATE_EVENT"

payload() {
  jq -cn --arg t "$1" --arg c "$2" --argjson b "$3" \
    '{hook_event_name:"PreToolUse",tool_name:$t,tool_input:({command:$c} + (if $b then {run_in_background:true} else {} end))}'
}
judge_forms() {
  local want="$1" label="$2" command="$3" reason="${4-}" form tool background via
  for form in "Bash false" "Bash true" "Monitor false"; do
    read -r tool background <<<"$form"
    for via in direct dispatched; do
      guard_invoke --via "$via" --hook "$POLLER" --payload "$(payload "$tool" "$command" "$background")"
      assert_exit "$label ($tool, background $background, $via)" "$want" "$GUARD_RC" "$GUARD_ERR"
      if ((want == 2)); then
        assert_contains "$label ($tool, background $background, $via): reason" "$GUARD_ERR" "$reason"
      else
        assert_silent "$label ($tool, background $background, $via): the call is unchanged" "$GUARD_OUT$GUARD_ERR"
      fi
    done
  done
}
passes() { judge_forms 0 "passes: $1" "$1"; }
RUN_REASON='Add `-i 20` or more'
CHECKS_REASON='Name `-i 10` or more'
refuses_run() { judge_forms 2 "refused: $1" "$1" "$RUN_REASON"; }
refuses_checks() { judge_forms 2 "refused: $1" "$1" "$CHECKS_REASON"; }

passes 'gh run watch 77 -R o/r --interval 20 --exit-status >/dev/null'
passes 'gh run watch 77 -R o/r -i 30 --exit-status >/dev/null 2>&1'
passes 'timeout 590 gh run watch 77 -R o/r --interval 60'
refuses_run 'gh run watch 77 -R o/r'
refuses_run 'gh run watch 77 -R o/r --exit-status >/dev/null 2>&1'
refuses_run 'gh run watch 77 -R o/r -i 3'
refuses_run 'gh run watch 77 -R o/r --interval 19'
refuses_run 'gh run watch 77 -R o/r -i $N'
refuses_run 'gh run watch 77 -R o/r -i 030'
refuses_run "$LISTEN; gh run watch 77 -R o/r"

passes 'gh pr checks 5 -R o/r --watch'
passes 'gh pr checks 5 -R o/r --watch -i 10'
passes 'gh pr checks 5 -R o/r --watch --interval 90 > c.txt; tail -3 c.txt'
passes 'timeout 500 gh pr checks 5 -R o/r --watch --interval 30 | tail -9'
passes 'gh pr checks 5 -R o/r -i 1'
passes 'gh pr checks 5 -R o/r --watch --watch=false -i 1'
refuses_checks 'gh pr checks 5 -R o/r --watch -i 1 >/dev/null'
refuses_checks 'gh pr checks 5 -R o/r --watch -i 0'
refuses_checks 'gh pr checks 5 -R o/r --interval=9 --watch'
refuses_checks 'gh pr checks 5 -R o/r --watch -i 010'
refuses_checks 'gh pr checks 5 -R o/r --watch -i $N'
refuses_checks 'timeout 500 gh pr checks 5 -R o/r --watch -i 1'
refuses_checks 'for n in 1 2 3 4 5 6; do gh pr checks $n -R o/r --watch -i 1 >/dev/null & done; wait'

passes "for i in \$(seq 1 20); do s=\$(gh pr view 5 -R o/r --json state --jq .state); [ \"\$s\" = MERGED ] && break; sleep 45; done"
passes "until $MERGE_WAIT; do sleep 90; done"
passes 'for i in $(seq 50); do [ -s out.log ] && break; sleep 10; done; gh pr view 5 -R o/r --json state'
passes 'for i in $(seq 9); do gh run view 77 -R o/r --json status; sleep 10; done; gh pr view 5 -R o/r'
passes 'git commit -m x && git push origin b; for i in 1 2 3; do sleep 12; gh pr checks 5 -R o/r; done'
passes "$LISTEN --timeout 9m >/dev/null 2>&1; gh pr view 5 -R o/r --json state"
passes "E=$STATE_EVENT; gh event listen --resource https://github.com/o/r/pull/5 --event \"\$E\""

moves() {
  local command="$1" via
  for via in direct dispatched; do
    guard_invoke --via "$via" --hook "$FOREGROUND" --payload "$(payload Bash "$command" false)"
    assert_exit "moved to the background: $command ($via)" 0 "$GUARD_RC" "$GUARD_ERR"
    assert_eq "moved to the background, command unchanged: $command ($via)" "[true,$(jq -cn --arg c "$command" '$c')]" \
      "$(jq -c '.hookSpecificOutput.updatedInput | [.run_in_background, .command]' <<<"$GUARD_OUT")"
  done
}
moves 'gh pr checks 5 -R o/r --watch --interval 90 > c.txt; tail -3 c.txt'
moves "until $MERGE_WAIT; do sleep 90; done"
moves 'until [ -s out.log ]; do sleep 5; done; gh pr view 5 -R o/r --json state'
moves "until [ -s out.log ]; do sleep 5; done; $LISTEN"
guard_invoke --hook "$FOREGROUND" --payload "$(payload Bash 'tail -f /dev/null' false)"
assert_exit "still refused: tail -f /dev/null" 2 "$GUARD_RC"

report
