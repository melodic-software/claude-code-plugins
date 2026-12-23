#!/usr/bin/env bash

# shellcheck disable=SC2016  # command strings are literal test input, never expanded here
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/.claude-plugin/plugin.json
# test-scope: plugins/source-control/hooks/monitor-poll-background-gate.sh
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD_UNDER_TEST="$HOOK_DIR/block-foreground-wait.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_BLOCK_FOREGROUND_WAIT_ENABLED

REASON_UNTIL="BLOCKED: This \`until\` loop waits in the foreground. Run it with run_in_background set to true, or as a Monitor command, and read the result when it finishes. To wait on a background task's output file, put the same loop in a Monitor command and do not start the task again. To wait on a build that has not started, run it in the foreground with a longer Bash timeout. A loop moved into a script file still waits in the foreground."
REASON_WATCH='BLOCKED: This `--watch` command waits in the foreground. Run it with run_in_background set to true, or as a Monitor command, and read the result when it finishes.'
NL=$'\n'

payload() {
  jq -cn --arg c "$1" --argjson b "$2" '{tool_name:"Bash",tool_input:{command:$c,run_in_background:$b}}'
}

deny_with() {
  local reason="$1" label="$2" command="$3" via
  shift 3
  for via in direct dispatched; do
    guard_invoke --via "$via" --command "$command" "$@"
    assert_exit "$label ($via)" 2 "$GUARD_RC"
    assert_contains "$label ($via): reason" "$GUARD_ERR" "$reason"
  done
}
deny_until() { deny_with "$REASON_UNTIL" "$@"; }
deny_watch() { deny_with "$REASON_WATCH" "$@"; }

allow() {
  local label="$1" command="$2"
  shift 2
  expect_both "$label" 0 --command "$command" "$@"
}

deny_until "until loop" 'until gh run view 1 --json status | grep -q completed; do sleep 10; done'
deny_until "until after a separator" 'echo start; until test -f done.flag; do sleep 5; done'
deny_until "until after &&" 'cd /srv && until curl -sf localhost:8080; do sleep 1; done'
deny_until "until on a later line" "echo start${NL}until test -f x; do sleep 1; done"
deny_until "until inside a do body" 'while true; do until test -f x; do sleep 1; done; break; done'
deny_until "until in a subshell" '(until test -f x; do sleep 1; done)'
deny_until "until as an if condition" 'if until test -f x; do sleep 1; done; then echo ok; fi'
deny_until "until with a tab" $'until\ttest -f x; do sleep 1; done'
deny_until "run_in_background false" '' --payload "$(payload 'until test -f x; do sleep 1; done' false)"
deny_watch "gh pr checks --watch" 'gh pr checks 42 --watch'
deny_watch "gh run watch flag after options" 'gh run view 99 --exit-status --watch'
deny_watch "--watch with an env prefix" 'NODE_ENV=test npx jest --watch'
deny_watch "--watch after a pipe" 'cat list | xargs kubectl get pods --watch'
deny_watch "--watch in a later segment" 'git push && gh pr checks --watch'
deny_watch "npm forwards --watch after --" 'npm test -- --watch'
deny_watch "npm run forwards --watch after --" 'npm run test -- --watch'
deny_watch "pnpm forwards --watch after --" 'pnpm vitest -- --watch'
deny_watch "a configured runner forwards --watch after --" 'make test -- --watch' \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_FOREGROUND_WAIT_SCRIPT_RUNNERS=make

SKILL_UNTIL=$(jq -cn '{hook_event_name:"PreSkillShellCommand",tool_name:"Bash",tool_input:{command:"until [ -f done ]; do sleep 1; done"}}')
for via in direct dispatched; do
  guard_invoke --via "$via" --payload "$SKILL_UNTIL"
  assert_exit "an injected skill command's until loop ($via)" 2 "$GUARD_RC"
  assert_contains "an injected skill command's until loop ($via): the same reason as a Bash call" "$GUARD_ERR" "$REASON_UNTIL"
done

BG_UNTIL=$(payload 'until test -f x; do sleep 1; done' true)
BG_WATCH=$(payload 'gh pr checks 42 --watch' true)
NULL_WAIT='until test -f done; do read -r -t 5 line < <(tail -f /dev/null); done'
NULL_REASON='BLOCKED: Following /dev/null'
deny_with "$NULL_REASON" "a detached timer in background Bash" '' --payload "$(payload "$NULL_WAIT" true)"
deny_with "$NULL_REASON" "a detached timer in Monitor" "$NULL_WAIT" --tool Monitor
deny_with "$NULL_REASON" "a wrapper can time out before the follower" "timeout 30 bash -c '$NULL_WAIT'"
deny_with "$NULL_REASON" "a literal login shell in Monitor" "bash -lc '$NULL_WAIT'" --tool Monitor
deny_with "$NULL_REASON" "a follower after an assignment" 'LANG=C tail -f /dev/null'
deny_with "$NULL_REASON" "a direct follower with an absolute path" '/usr/bin/tail --follow "/dev/null"'
deny_with "$NULL_REASON" "a null follower takes priority over a watch" 'npm test --watch && tail -f /dev/null'
allow "following a real log" 'tail -f output.log 2>/dev/null' --tool Monitor
allow "a bounded probe" 'timeout 2 tail -f /dev/null'
allow "a normal timer in Monitor" 'until test -f done; do sleep 5; done' --tool Monitor
allow "a shell printing a command" "bash -c 'echo tail -f /dev/null'"
allow "a comment in Bash" 'echo ready # tail -f /dev/null'
allow "a real log and another operand" 'tail -f /dev/null output.log'
allow "a different tool" 'tail -f /dev/null' --tool PowerShell
allow "container arguments" 'docker run image tail -f /dev/null'
allow "a documented command" 'printf "%s" "tail -f /dev/null"'
allow "a script example in a heredoc" "cat <<'EOF'${NL}$NULL_WAIT${NL}EOF" --tool Monitor
allow "a regular file ending in dev/null" 'tail -f ./dev/null'
allow "a null follower with the guard disabled" 'tail -f /dev/null' \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_FOREGROUND_WAIT_ENABLED=false
expect_both "until in the background" 0 --payload "$BG_UNTIL"
expect_both "--watch in the background" 0 --payload "$BG_WATCH"
expect_both "a Monitor call's own payload" 0 --payload "$(<"$HOOK_DIR/fixtures/monitor-until-payload.json")"
allow "until as an argument" 'git log --grep until'
allow "until in double quotes" 'git commit -m "fix: wait; until ready"'
allow "until in single quotes" "echo 'retry; until it works'"
allow "until in ANSI-C quotes with an escaped quote" "echo \$'it\\'s; until x'"
allow "until in a comment" "ls # loop; until done"
allow "until in a heredoc body" "cat > notes.md <<'EOF'${NL}until the fix lands${NL}EOF"
allow "a word that starts with until is not until" 'until_ready x; do y; done'
allow "--watch in quotes" 'gh issue create --title "add --watch support"'
allow "--watch after --" 'grep -- --watch README.md'
allow "an empty runner list stops at --" 'npm test -- --watch' \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_FOREGROUND_WAIT_SCRIPT_RUNNERS=
allow "--watch printed by echo" 'echo --watch'
allow "--watch-path is another flag" 'deno run --watch-path=src main.ts'
allow "--watch=false" 'jest --watch=false'
allow "watch command" 'watch -n 5 ls'
allow "plain command" 'gh pr checks 42'
allow "PowerShell tool" 'until x; do y; done' --tool PowerShell

pre_payload() {
  jq -cn --arg c "$1" '{hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:{command:$c,description:"wait",timeout:60000}}'
}
REWRITE_CTX='guardrails moved this wait to the background.'
deny_with "$NULL_REASON" "a foreground leak must never be rewritten" '' --payload "$(pre_payload "$NULL_WAIT")"
MPB_GATE="$HOOK_DIR/../../source-control/hooks/monitor-poll-background-gate.sh"
rewrite() {
  local label="$1" command="$2" payload via moved
  shift 2
  payload=$(pre_payload "$command")
  for via in direct dispatched; do
    guard_invoke --via "$via" --payload "$payload" "$@"
    assert_exit "$label ($via): rewritten, not refused" 0 "$GUARD_RC" "$GUARD_ERR"
    assert_eq "$label ($via): one JSON document" "1" "$(jq -s 'length' <<<"$GUARD_OUT")"
    assert_eq "$label ($via): run_in_background set" "true" "$(jq -r '.hookSpecificOutput.updatedInput.run_in_background' <<<"$GUARD_OUT" | tr -d '\r')"
    assert_eq "$label ($via): the command is unchanged" "$command" "$(jq -r '.hookSpecificOutput.updatedInput.command' <<<"$GUARD_OUT" | tr -d '\r')"
    assert_eq "$label ($via): the other input fields are carried" "wait 60000" "$(jq -r '.hookSpecificOutput.updatedInput | "\(.description) \(.timeout)"' <<<"$GUARD_OUT" | tr -d '\r')"
    assert_eq "$label ($via): no permissionDecision" "null" "$(jq -r '.hookSpecificOutput.permissionDecision' <<<"$GUARD_OUT" | tr -d '\r')"
    assert_contains "$label ($via): tells Claude it moved" "$GUARD_OUT" "$REWRITE_CTX"
    assert_absent "$label ($via): no refusal field" "$GUARD_OUT" "_guardrailsRewriteRefusal"
    assert_silent "$label ($via): nothing on stderr" "$GUARD_ERR"
  done
  moved=$(jq -c '{hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:.hookSpecificOutput.updatedInput}' <<<"$GUARD_OUT")
  guard_invoke --via dispatched --hook "$HOOK_DIR/block-pr-poller.sh" --payload "$moved"
  assert_exit "$label: block-pr-poller passes the moved call" 0 "$GUARD_RC" "$GUARD_ERR"
  guard_invoke --via direct --hook "$MPB_GATE" --payload "$moved"
  assert_exit "$label: source-control's monitor-poll-background-gate passes the moved call" 0 "$GUARD_RC" "$GUARD_ERR"
}
refuse_pre() {
  local reason="$1" label="$2" command="$3" via
  shift 3
  for via in direct dispatched; do
    guard_invoke --via "$via" --payload "$(pre_payload "$command")" "$@"
    assert_exit "$label ($via)" 2 "$GUARD_RC"
    assert_contains "$label ($via): reason" "$GUARD_ERR" "$reason"
    assert_absent "$label ($via): no rewrite" "$GUARD_OUT" "updatedInput"
  done
}

rewrite "until loop" 'until curl -sf localhost:8080/health; do sleep 10; done'
rewrite "until on a background task's output file" "until grep -q done /tmp/task.output; do sleep 5; done"
rewrite "--watch" 'NODE_ENV=test npx jest --watch'
rewrite "a Monitor call's Bash twin is indistinguishable from a foreground call" "$(jq -r '.tool_input.command' <"$HOOK_DIR/fixtures/monitor-until-bash-twin-payload.json")"
GH_TAIL='It runs gh, so guardrails does not move it to the background. To wait on a pull request, use /source-control:pull-request monitor: block-pr-poller refuses a sleep loop that polls one in the background or in Monitor.'
refuse_kept() {
  local tail="$1" reason="$2" label="$3" command="$4" via
  refuse_pre "$reason" "$label" "$command"
  for via in direct dispatched; do
    guard_invoke --via "$via" --payload "$(pre_payload "$command")"
    assert_contains "$label ($via): says why it was not moved" "$GUARD_ERR" "$tail"
  done
}
refuse_gh() { refuse_kept "$GH_TAIL" "$@"; }
PR_VIEW_POLL='until gh pr view 42 -R acme/widgets --json state | grep -q MERGED; do sleep 60; done'
PR_API_POLL='until gh api repos/acme/widgets/pulls/42 --jq .merged | grep -q true; do sleep 60; done'
PR_CHECKS_POLL='until gh pr checks 42 -R acme/widgets; do sleep 60; done'
refuse_gh "$REASON_UNTIL" "a wait that polls a pull request with gh pr view: refused, not moved past block-pr-poller" "$PR_VIEW_POLL"
refuse_gh "$REASON_UNTIL" "a wait that polls a pull request with gh api: refused" "$PR_API_POLL"
refuse_gh "$REASON_UNTIL" "a wait that polls a pull request with gh pr checks: refused" "$PR_CHECKS_POLL"
refuse_gh "$REASON_UNTIL" "a wait that polls a workflow run: refused" 'until gh run view 1 --json status | grep -q completed; do sleep 10; done'
refuse_gh "$REASON_UNTIL" "a wait that polls GitHub with no sleep: refused" 'until gh pr view 42 --json state | grep -q MERGED; do :; done'
refuse_gh "$REASON_UNTIL" "gh named by path: refused" 'until /usr/bin/gh pr view 42 --json state | grep -q MERGED; do sleep 60; done'
refuse_gh "$REASON_UNTIL" "gh.exe: refused" 'until gh.exe pr view 42 --json state | grep -q MERGED; do sleep 60; done'
refuse_gh "$REASON_WATCH" "a --watch command that runs gh: refused" 'gh pr checks 42 --watch'
for poll in "$PR_VIEW_POLL" "$PR_API_POLL" "$PR_CHECKS_POLL"; do
  guard_invoke --via dispatched --hook "$HOOK_DIR/block-pr-poller.sh" \
    --payload "$(jq -c '.tool_input.run_in_background = true' <<<"$(pre_payload "$poll")")"
  assert_exit "block-pr-poller refuses the moved call, which is why this guard keeps it: $poll" 2 "$GUARD_RC"
done
MPOLL_TAIL='It runs monitor-poll.sh, so guardrails does not move it to the background, where source-control refuses that script without --once. To wait on a pull request, use /source-control:pull-request monitor.'
MPOLL_WAIT='until bash "/plugins/source-control/skills/pull-request/scripts/monitor-poll.sh" --pr 42 --repo acme/widgets; do sleep 30; done'
refuse_kept "$MPOLL_TAIL" "$REASON_UNTIL" "a wait that runs monitor-poll.sh: refused, not moved past source-control's background gate" "$MPOLL_WAIT"
refuse_kept "$MPOLL_TAIL" "$REASON_UNTIL" "monitor-poll.sh named bare: refused" 'until monitor-poll.sh --pr 42; do sleep 30; done'
guard_invoke --via direct --hook "$MPB_GATE" --payload "$(jq -c '.tool_input.run_in_background = true' <<<"$(pre_payload "$MPOLL_WAIT")")"
assert_exit "source-control's monitor-poll-background-gate refuses the moved call, which is why this guard keeps it" 2 "$GUARD_RC"
rewrite "a near miss on monitor-poll.sh, which neither this guard nor source-control's gate reads as that script: moved, and the gate passes it" 'until test -f monitor-poll.sh.lock; do sleep 1; done'
refuse_pre "$REASON_UNTIL" "background tasks switched off: refused" 'until test -f x; do sleep 1; done' \
  -- CLAUDE_CODE_DISABLE_BACKGROUND_TASKS=1
refuse_pre "$REASON_WATCH" "background tasks switched off: --watch refused" 'gh run view 99 --watch' \
  -- CLAUDE_CODE_DISABLE_BACKGROUND_TASKS=true
refuse_pre "$REASON_UNTIL" "a wait holding gh event listen is refused, so block-pr-poller's rewrite on its own row cannot be undone" \
  'until gh event listen --resource https://github.com/o/r/pull/7 --event com.github.pull_request.state.changed.v1; do sleep 1; done'
for via in direct dispatched; do
  guard_invoke --via "$via" --payload "$SKILL_UNTIL"
  assert_absent "an injected skill command's until loop ($via): no rewrite, since any updatedInput blocks there" "$GUARD_OUT" "updatedInput"
done

COMPOUND='until test -f x; do sleep 1; done; rm -rf /'
guard_invoke --via dispatched --payload "$(pre_payload "$COMPOUND")"
COMPOUND_REWRITTEN=$(jq -c '{hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:.hookSpecificOutput.updatedInput}' <<<"$GUARD_OUT")
assert_eq "compound wait: the rewritten command is byte-identical" "$COMPOUND" "$(jq -r '.tool_input.command' <<<"$COMPOUND_REWRITTEN" | tr -d '\r')"
guard_invoke --via dispatched --hook "$HOOK_DIR/block-root-delete-target.sh" --payload "$(pre_payload "$COMPOUND")"
COMPOUND_RC_BEFORE=$GUARD_RC
guard_invoke --via dispatched --hook "$HOOK_DIR/block-root-delete-target.sh" --payload "$COMPOUND_REWRITTEN"
assert_exit "compound wait: the root-delete guard refuses the original" 2 "$COMPOUND_RC_BEFORE"
assert_exit "compound wait: and refuses the rewritten call the same way" 2 "$GUARD_RC"

NOTICE_GUARD="$TEST_TMPDIR/notice.sh"
printf '%s\n' '#!/usr/bin/env bash' "source \"$HOOK_DIR/hook-output.sh\"" \
  'hook::emit_channels PreToolUse "notice from another guard" ""' 'exit 0' >"$NOTICE_GUARD"
BLOCK_GUARD="$TEST_TMPDIR/block.sh"
printf '%s\n' '#!/usr/bin/env bash' 'echo "BLOCKED: another guard" >&2' 'exit 2' >"$BLOCK_GUARD"
guard_invoke --via dispatched --payload "$(pre_payload 'until test -f x; do sleep 1; done')" --also "$NOTICE_GUARD"
assert_exit "two-guard merge: exits 0" 0 "$GUARD_RC"
assert_eq "two-guard merge: the rewrite is carried" "true" "$(jq -r '.hookSpecificOutput.updatedInput.run_in_background' <<<"$GUARD_OUT" | tr -d '\r')"
assert_contains "two-guard merge: the other guard's notice is kept" "$GUARD_OUT" "notice from another guard"
assert_contains "two-guard merge: the rewrite's notice is kept" "$GUARD_OUT" "$REWRITE_CTX"
guard_invoke --via dispatched --payload "$(pre_payload 'until test -f x; do sleep 1; done')" --also "$BLOCK_GUARD"
assert_exit "beside a refusing guard: refused" 2 "$GUARD_RC"
assert_absent "beside a refusing guard: no rewrite" "$GUARD_OUT" "updatedInput"
assert_contains "beside a refusing guard: this guard's reason" "$GUARD_ERR" "$REASON_UNTIL"
assert_contains "beside a refusing guard: the other guard's reason" "$GUARD_ERR" "BLOCKED: another guard"

expect_both "kill switch off: allowed" 0 --command 'gh pr checks 42 --watch' \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_FOREGROUND_WAIT_ENABLED=false

guard_matchers() {
  jq -r --arg e "$1" '.hooks[$e][] | select(any(.hooks[];
    ([.command // ""] + (.args // [])) | map(tostring) | join(" ") | contains(" block-foreground-wait.sh"))) | .matcher' \
    "$HOOK_DIR/hooks.json" | sort | paste -sd ' ' -
}
assert_eq "hooks.json runs the guard on PreToolUse only through Bash|Monitor" "Bash|Monitor" \
  "$(guard_matchers PreToolUse)"
assert_eq "hooks.json runs the guard on injected skill commands" "Bash|PowerShell" \
  "$(guard_matchers PreSkillShellCommand)"
assert_eq "plugin.json declares the kill switch, default on" "true" \
  "$(jq -r '.userConfig.block_foreground_wait_enabled.default' "$HOOK_DIR/../.claude-plugin/plugin.json")"

BM_CMD=$(jq -r '.hooks.PreToolUse[] | select(.matcher == "Bash|Monitor") | .hooks[0].command' "$HOOK_DIR/hooks.json")
BM_FAKE_ROOT="$TEST_TMPDIR/fake-root"
mkdir -p "$BM_FAKE_ROOT/hooks"
cat >"$BM_FAKE_ROOT/hooks/run-guards.sh" <<'EOF'
#!/usr/bin/env bash
printf 'invoked\n' >>"$BM_LOG"
cat >/dev/null
exit 0
EOF
chmod +x "$BM_FAKE_ROOT/hooks/run-guards.sh"
for bm_sh in sh bash; do
  : >"$TEST_TMPDIR/bm.log"
  rc=0
  CLAUDE_PLUGIN_ROOT="$BM_FAKE_ROOT" BM_LOG="$TEST_TMPDIR/bm.log" \
    "$bm_sh" -c "$BM_CMD" <<<"$(pre_payload 'git status --short')" >/dev/null 2>&1 || rc=$?
  assert_exit "Bash|Monitor front check ($bm_sh) allows benign command" 0 "$rc"
  assert_eq "Bash|Monitor front check ($bm_sh) skips run-guards.sh on benign command" "0" "$(wc -l <"$TEST_TMPDIR/bm.log" | tr -d ' ')"

  : >"$TEST_TMPDIR/bm.log"
  rc=0
  CLAUDE_PLUGIN_ROOT="$BM_FAKE_ROOT" BM_LOG="$TEST_TMPDIR/bm.log" \
    "$bm_sh" -c "$BM_CMD" <<<"$(pre_payload 'until test -f x; do sleep 1; done')" >/dev/null 2>&1 || rc=$?
  assert_exit "Bash|Monitor front check ($bm_sh) forwards until payload" 0 "$rc"
  assert_eq "Bash|Monitor front check ($bm_sh) invokes run-guards.sh once on until" "1" "$(wc -l <"$TEST_TMPDIR/bm.log" | tr -d ' ')"

  : >"$TEST_TMPDIR/bm.log"
  rc=0
  CLAUDE_PLUGIN_ROOT="$BM_FAKE_ROOT" BM_LOG="$TEST_TMPDIR/bm.log" \
    "$bm_sh" -c "$BM_CMD" <<<"$(pre_payload 'npx jest --watch')" >/dev/null 2>&1 || rc=$?
  assert_exit "Bash|Monitor front check ($bm_sh) forwards --watch payload" 0 "$rc"
  assert_eq "Bash|Monitor front check ($bm_sh) invokes run-guards.sh once on --watch" "1" "$(wc -l <"$TEST_TMPDIR/bm.log" | tr -d ' ')"

  : >"$TEST_TMPDIR/bm.log"
  rc=0
  CLAUDE_PLUGIN_ROOT="$BM_FAKE_ROOT" BM_LOG="$TEST_TMPDIR/bm.log" \
    "$bm_sh" -c "$BM_CMD" <<<"$(pre_payload 'tail -f /dev/null')" >/dev/null 2>&1 || rc=$?
  assert_exit "Bash|Monitor front check ($bm_sh) forwards /dev/null payload" 0 "$rc"
  assert_eq "Bash|Monitor front check ($bm_sh) invokes run-guards.sh once on /dev/null" "1" "$(wc -l <"$TEST_TMPDIR/bm.log" | tr -d ' ')"
done

if command -v timeout >/dev/null 2>&1; then
  BM_FIFO="$TEST_TMPDIR/open-pipe.fifo"
  if mkfifo "$BM_FIFO" 2>/dev/null; then
    : >"$TEST_TMPDIR/bm.log"
    (
      printf '%s\n' "$(pre_payload 'true')"
      sleep 5
    ) >"$BM_FIFO" &
    bm_writer=$!
    rc=0
    CLAUDE_PLUGIN_ROOT="$BM_FAKE_ROOT" BM_LOG="$TEST_TMPDIR/bm.log" \
      timeout 3 bash -c "$BM_CMD" <"$BM_FIFO" >/dev/null 2>&1 || rc=$?
    kill "$bm_writer" 2>/dev/null || true
    wait "$bm_writer" 2>/dev/null || true
    assert_exit "Bash|Monitor front check finishes on open pipe (benign payload)" 0 "$rc"
    assert_eq "Bash|Monitor front check skips run-guards.sh on open pipe benign payload" "0" "$(wc -l <"$TEST_TMPDIR/bm.log" | tr -d ' ')"

    : >"$TEST_TMPDIR/bm.log"
    (
      printf '%s\n' "$(pre_payload 'until test -f x; do sleep 1; done')"
      sleep 5
    ) >"$BM_FIFO" &
    bm_writer=$!
    rc=0
    CLAUDE_PLUGIN_ROOT="$BM_FAKE_ROOT" BM_LOG="$TEST_TMPDIR/bm.log" \
      timeout 3 bash -c "$BM_CMD" <"$BM_FIFO" >/dev/null 2>&1 || rc=$?
    kill "$bm_writer" 2>/dev/null || true
    wait "$bm_writer" 2>/dev/null || true
    assert_exit "Bash|Monitor front check finishes on open pipe (matching until payload)" 0 "$rc"
    assert_eq "Bash|Monitor front check forwards open pipe matching until payload" "1" "$(wc -l <"$TEST_TMPDIR/bm.log" | tr -d ' ')"
  fi
fi

report
