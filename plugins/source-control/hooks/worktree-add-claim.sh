#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_WORKTREE_ADD_CLAIM_ENABLED:-true}" == "true" ]] || exit 0
HOOK_DIR="${BASH_SOURCE[0]%/*}"
[[ "$HOOK_DIR" == "${BASH_SOURCE[0]}" ]] && HOOK_DIR=.

# shellcheck source=hook-json.sh
source "$HOOK_DIR/hook-json.sh"
# shellcheck source=hook-shell-words.sh
source "$HOOK_DIR/hook-shell-words.sh"
# shellcheck source=hook-bash-parse.sh
source "$HOOK_DIR/hook-bash-parse.sh"
hook::bps_cap_timeout 10
# shellcheck source=hook-stdin.sh
source "$HOOK_DIR/hook-stdin.sh"
# shellcheck source=hook-output.sh
source "$HOOK_DIR/hook-output.sh"
# shellcheck source=hook-git-parse.sh
source "$HOOK_DIR/hook-git-parse.sh"
# shellcheck source=worktree-path-lib.sh
source "$HOOK_DIR/worktree-path-lib.sh"
hook::buffer_stdin_to INPUT || exit 0

hook::require jq "PostToolUse" "source-control" "$INPUT"

COMMAND=$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null)
COMMAND="${COMMAND//$'\r'/}"
[[ -n "$COMMAND" ]] || exit 0
[[ "$COMMAND" =~ (^|[^[:alnum:]_.-])[Gg][Ii][Tt][^[:alnum:]_-] ]] || exit 0
[[ "$COMMAND" == *worktree* ]] || exit 0
[[ "$COMMAND" == *add* ]] || exit 0

HOOK_CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null)
HOOK_CWD="${HOOK_CWD//$'\r'/}"
SESSION=$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
SESSION="${SESSION//$'\r'/}"

CLAIM="$HOOK_DIR/../scripts/worktree-claim.sh"
[[ -f "$CLAIM" ]] || exit 0

CLAIM_TARGETS=()

# shellcheck disable=SC2329  # invoked indirectly as the hook::bash_parse_segments callback
collect_add() {
  local abs
  # shellcheck disable=SC2310  # the return status IS the verdict; abs is read only on 0
  if worktree_add_target_to abs collect_add "$HOOK_CWD" "$@"; then
    CLAIM_TARGETS+=("$abs")
  fi
  return 0
}

HOOK_BPS_FAIL_OPEN=1
hook::bash_parse_segments "$COMMAND" collect_add
HOOK_BPS_FAIL_OPEN=0

((${#CLAIM_TARGETS[@]})) || exit 0

foreign=""
failed=""

for target in "${CLAIM_TARGETS[@]}"; do
  args=(claim "$target" ${SESSION:+--session-id "$SESSION"})
  claim_rc=0
  { bash "$CLAIM" "${args[@]}" >/dev/null; } 2>/dev/null || claim_rc=$?
  case "$claim_rc" in
    0) ;;
    4) foreign+="${foreign:+, }$target" ;;
    *) failed+="${failed:+, }$target" ;;
  esac
done

message=""
if [[ -n "$foreign" ]]; then
  message="$foreign already carries another session's live claim; it was not claimed for this session."
fi
if [[ -n "$failed" ]]; then
  message+="${message:+ }Worktree claim failed for $failed. Verify ownership and retry the claim before working there."
fi
[[ -z "$message" ]] || hook::emit_channels PostToolUse "source-control: $message" ""

exit 0
