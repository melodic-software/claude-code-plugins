#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_MONITOR_POLL_BACKGROUND_GATE_ENABLED:-true}" == "true" ]] || exit 0
HOOK_DIR="${BASH_SOURCE[0]%/*}"
[[ "$HOOK_DIR" == "${BASH_SOURCE[0]}" ]] && HOOK_DIR=.

# shellcheck source=hook-json.sh
source "$HOOK_DIR/hook-json.sh"
# shellcheck source=hook-stdin.sh
source "$HOOK_DIR/hook-stdin.sh"
# shellcheck source=hook-output.sh
source "$HOOK_DIR/hook-output.sh"
hook::buffer_stdin_to INPUT || exit 0

[[ "$INPUT" == *monitor-poll.sh* && "$INPUT" == *run_in_background* ]] || exit 0

hook::require jq "PreToolUse" "source-control" "$INPUT"

hook::jq_fields "$INPUT" '.tool_name' '.tool_input.command' '.tool_input.run_in_background // false | tostring' || exit 0
((HOOK_JQ_FIELDS_NUL)) && exit 0

MPB_TOOL="${HOOK_JQ_FIELDS[0]}"
MPB_COMMAND="${HOOK_JQ_FIELDS[1]}"
MPB_BACKGROUND="${HOOK_JQ_FIELDS[2]}"

[[ "$MPB_TOOL" == Bash && "$MPB_BACKGROUND" == true ]] || exit 0
[[ "$MPB_COMMAND" =~ (^|[^[:alnum:]_.-])monitor-poll\.sh([^[:alnum:]_.-]|$) ]] || exit 0

MPB_ONE_SHOT_RE='(^|[[:space:]"'\''])--(once|until-settled|snapshot|verdict)([[:space:]=;&|)"'\'']|$)'
[[ "$MPB_COMMAND" =~ $MPB_ONE_SHOT_RE ]] && exit 0

# magic-id: allow 30-minute Monitor tool example timeout in ms (https://docs.anthropic.com/en/docs/claude-code/hooks)
echo "BLOCKED: monitor-poll.sh started with run_in_background and no --until-settled (or --once) notifies only when it exits, and a PR watch runs until the PR merges or closes, so every line it prints sits unread in its output file. Arm the watch with the Monitor tool instead, which delivers each line as it prints: Monitor(description: \"PR #<N> CI + comments\", timeout_ms: 1800000, command: <this same command>), and re-arm it on the deadline notice while the PR is still open, per the pull-request skill's reference/monitor-auto-watch.md §3.0.1. To wake once when checks settle or an urgent event fires through Bash, add --until-settled (or add --once to read one batch of lines)." >&2
exit 2
