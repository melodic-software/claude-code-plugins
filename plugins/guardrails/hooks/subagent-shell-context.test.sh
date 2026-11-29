#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/hooks.json

set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/subagent-shell-context.mjs"
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"

if ! command -v node >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: node and jq are required" >&2
  exit 0
fi

run() { env "${@:2}" node "$HOOK" <<<"$1"; }

out=$(run '{"hook_event_name":"SubagentStart","agent_id":"a1","agent_type":"general-purpose"}')
assert_eq "SubagentStart output names its event" "SubagentStart" \
  "$(jq -r '.hookSpecificOutput.hookEventName' <<<"$out")"
context=$(jq -r '.hookSpecificOutput.additionalContext' <<<"$out")
assert_contains "the context says one command per call" "$context" "one command per call"
assert_contains "the context says absolute paths" "$context" "absolute paths"
assert_contains "the context names git -C" "$context" "git -C <dir>"
assert_eq "the context is one line" "1" "$(wc -l <<<"$context" | tr -d ' ')"

assert_eq "the payload is not parsed, so a malformed one still gets the context" "SubagentStart" \
  "$(jq -r '.hookSpecificOutput.hookEventName' <<<"$(run 'not json')")"
assert_eq "the cd-prefix guard turned off prints nothing" "" \
  "$(run '{"hook_event_name":"SubagentStart","agent_type":"Explore"}' CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED=false)"
assert_eq "any value other than true turns it off, as in the guard" "" \
  "$(run '{"hook_event_name":"SubagentStart","agent_type":"Explore"}' CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED=0)"
assert_eq "an empty value keeps it on, as in the guard" "SubagentStart" \
  "$(jq -r '.hookSpecificOutput.hookEventName' <<<"$(run '{"hook_event_name":"SubagentStart"}' CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED=)")"

jq -e '.hooks.SubagentStart[].hooks[] | select((.args // []) | any(endswith("/hooks/subagent-shell-context.mjs")))' \
  "$HOOK_DIR/hooks.json" >/dev/null
assert_eq "hooks.json registers the hook on SubagentStart" "0" "$?"

report
