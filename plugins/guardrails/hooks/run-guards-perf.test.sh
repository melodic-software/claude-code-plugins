#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/*.sh plugins/guardrails/hooks/hooks.json lib/hook-json.sh
set -uo pipefail

TEST_TMPDIR="$(mktemp -d "${TMPDIR:-/tmp}/run-guards-perf-test.XXXXXX")" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free

w_cmd=$(jq -r '.hooks.PreToolUse[] | select(.matcher == "Write|Edit|NotebookEdit") | .hooks[0].command' <"$HOOK_DIR/hooks.json")
w_off_rc=0
w_off_out=$(
  CLAUDE_PLUGIN_ROOT="$HOOK_DIR/.." \
    CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_ENABLED=false \
    CLAUDE_PLUGIN_OPTION_HARDCODED_PATH_CHECK_ENABLED=false \
    CLAUDE_PLUGIN_OPTION_BLOCK_WINDOWS_DRIVE_TMP_ENABLED=false \
    CLAUDE_PLUGIN_OPTION_BLOCK_MAIN_CHECKOUT_EDIT_ENABLED=false \
    CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED=false \
    CLAUDE_PLUGIN_OPTION_SETTINGS_WRITE_ASK_ENABLED=false \
    "$BASH" -c "$w_cmd" <<<'not-json-at-all' 2>&1
) || w_off_rc=$?
assert_exit "all-disabled Write row skips stdin parse and exits 0" 0 "$w_off_rc"
assert_eq "all-disabled Write row stays silent" "" "$w_off_out"

big_body=$(printf 'line %.0s' $(seq 1 900))
big_json=$(jq -nc --arg c "$big_body" '{tool_name:"Write",tool_input:{file_path:"docs/big.md",content:$c}}')
big_rc=0
big_got=$(
  # shellcheck source=hook-json.sh
  source "$HOOK_DIR/hook-json.sh"
  hook::_fast_fields "$big_json" .tool_name .tool_input.content
) || big_rc=$?
assert_exit "hook::_fast_fields bails to jq for >4096 B payloads" 2 "$big_rc"
assert_eq "hook::_fast_fields emits nothing on bail" "" "$big_got"

esc_body=$(printf 'a\\nb\\nc\\nd\\ne\\nf\\ng\\nh\\n%.0s' $(seq 1 6))
esc_json="{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"docs/e.md\",\"content\":\"$esc_body\"}}"
esc_rc=0
(
  # shellcheck source=hook-json.sh
  source "$HOOK_DIR/hook-json.sh"
  hook::_fast_fields "$esc_json" .tool_name .tool_input.content
) || esc_rc=$?
assert_exit "hook::_fast_fields bails to jq for >32 escapes" 2 "$esc_rc"

MOST_COMPOUND_PIDS=5
compound_pids=$(
  export CLAUDE_CODE_SESSION_ATTENDED=0 CLAUDE_PLUGIN_ROOT="$HOOK_DIR/.." CLAUDE_PLUGIN_DATA="$TEST_TMPDIR/data"
  xtrace_pid_count "$(benign_row_xtrace "$HOOK_DIR/run-guards.sh" "$COMPOUND_PAYLOAD")"
)
if ((compound_pids >= 1 && compound_pids <= MOST_COMPOUND_PIDS)); then
  ok "benign compound Bash dispatcher forks no more than the shared parse needs"
else
  bad "benign compound Bash dispatcher forks no more than the shared parse needs: $compound_pids processes, at most $MOST_COMPOUND_PIDS"
fi

report
