#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/hooks.json
# shellcheck disable=SC2016  # expected guidance strings contain literal $VAR and $(...) text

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

out=$(run '{"hook_event_name":"SubagentStart","agent_id":"a1","agent_type":"general-purpose"}' CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED=true)
assert_eq "SubagentStart output names its event" "SubagentStart" \
  "$(jq -r '.hookSpecificOutput.hookEventName' <<<"$out")"
context=$(jq -r '.hookSpecificOutput.additionalContext' <<<"$out")
assert_contains "the context says one command per call" "$context" "one command per call"
assert_contains "the context says absolute paths" "$context" "absolute paths"
assert_contains "the context says literal absolute paths" "$context" "literal absolute paths"
assert_contains "the context names git -C" "$context" "git -C <dir>"
assert_contains "the context warns against git path expansions" "$context" '$VAR or $(...)'
assert_contains "the context warns against parallel discard batches" "$context" "never in the same parallel batch"
assert_contains "the context warns against foreground until loops" "$context" "foreground until loop"
assert_contains "the context includes the cd-prefix block notice when enabled" "$context" "opens with cd"
assert_absent "the context holds no single quote" "$context" "'"
assert_eq "the context is one line" "1" "$(wc -l <<<"$context" | tr -d ' ')"

assert_eq "the payload is not parsed, so a malformed one still gets the context" "SubagentStart" \
  "$(jq -r '.hookSpecificOutput.hookEventName' <<<"$(run 'not json')")"

off_out=$(run '{"hook_event_name":"SubagentStart","agent_type":"Explore"}' CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED=false)
assert_eq "the cd-prefix guard turned off still emits SubagentStart context" "SubagentStart" \
  "$(jq -r '.hookSpecificOutput.hookEventName' <<<"$off_out")"
off_context=$(jq -r '.hookSpecificOutput.additionalContext' <<<"$off_out")
assert_contains "cd-prefix off: still says one command per call" "$off_context" "one command per call"
assert_contains "cd-prefix off: still says literal absolute paths" "$off_context" "literal absolute paths"
assert_contains "cd-prefix off: still names git -C" "$off_context" "git -C <dir>"
assert_contains "cd-prefix off: still warns against git path expansions" "$off_context" '$VAR or $(...)'
assert_contains "cd-prefix off: still warns against parallel discard batches" "$off_context" "never in the same parallel batch"
assert_contains "cd-prefix off: still warns against foreground until loops" "$off_context" "foreground until loop"
assert_absent "cd-prefix off: omits the cd-prefix block notice" "$off_context" "opens with cd"
assert_absent "cd-prefix off: omits no cd prefix" "$off_context" "no cd prefix"
assert_absent "cd-prefix off: holds no single quote" "$off_context" "'"
assert_eq "cd-prefix off: context is one line" "1" "$(wc -l <<<"$off_context" | tr -d ' ')"

zero_out=$(run '{"hook_event_name":"SubagentStart","agent_type":"Explore"}' CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED=0)
assert_eq "any non-true value keeps the decoupled context" "$off_context" \
  "$(jq -r '.hookSpecificOutput.additionalContext' <<<"$zero_out")"

empty_out=$(run '{"hook_event_name":"SubagentStart"}' CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED=)
assert_eq "an empty value leaves the cd-prefix clause off, as in the guard" "$off_context" \
  "$(jq -r '.hookSpecificOutput.additionalContext' <<<"$empty_out")"

disabled_out=$(run '{"hook_event_name":"SubagentStart","agent_type":"Explore"}' CLAUDE_PLUGIN_OPTION_SUBAGENT_START_ENABLED=false)
assert_eq "subagent_start_enabled=false emits no output" "" "$disabled_out"
enabled_out=$(run '{"hook_event_name":"SubagentStart","agent_type":"Explore"}' CLAUDE_PLUGIN_OPTION_SUBAGENT_START_ENABLED=true)
assert_eq "subagent_start_enabled=true emits SubagentStart context" "SubagentStart" \
  "$(jq -r '.hookSpecificOutput.hookEventName' <<<"$enabled_out")"

jq -e '.hooks.SubagentStart[].hooks[] | select((.args // []) | any(endswith("/hooks/subagent-shell-context.mjs")))' \
  "$HOOK_DIR/hooks.json" >/dev/null
assert_eq "hooks.json registers the hook on SubagentStart" "0" "$?"
jq -e '[.hooks.SessionStart[].hooks[] | select((.args // []) | any(endswith("/hooks/subagent-shell-context.mjs")))] | length == 0' \
  "$HOOK_DIR/hooks.json" >/dev/null
assert_eq "hooks.json does not register the hook on SessionStart" "0" "$?"

report
