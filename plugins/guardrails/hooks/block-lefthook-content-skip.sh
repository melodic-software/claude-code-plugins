#!/usr/bin/env bash

set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-lefthook-content-skip PreToolUse open 0 2
# shellcheck source=hook-json.sh
source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-stdin.sh
source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
source "$_HOOK_SELF/hook-output.sh" || exit 70
# shellcheck source=lefthook-content-skip.sh
source "$_HOOK_SELF/lefthook-content-skip.sh" || exit 70

hook::buffer_stdin_to INPUT || {
  rc=$?
  ((rc == 2)) && exit 2
  exit 0
}
hook::require jq "PreToolUse" guardrails "$INPUT"

jq_rc=0
hook::jq_fields "$INPUT" '.tool_name' '.tool_input.file_path' \
  '.tool_input.content' '.tool_input.new_string' '.tool_input.old_string' || jq_rc=$?
guard::payload_verdict "$jq_rc" || exit $(($? == 3 ? 0 : 2))

case "${HOOK_JQ_FIELDS[0]}" in
  Write | Edit) ;;
  *) exit 0 ;;
esac
LCS_PATH="${HOOK_JQ_FIELDS[1]}"
lefthook::is_local_config "$LCS_PATH" || exit 0

lcs_block() {
  printf '%s\n' "BLOCKED: this ${HOOK_JQ_FIELDS[0]} of $LCS_PATH $1. $LEFTHOOK_CONTENT_SKIP_MSG" >&2
  exit 2
}

if [[ "${HOOK_JQ_FIELDS[0]}" == Write ]]; then
  lefthook::names_content_job "${HOOK_JQ_FIELDS[2]}" && lcs_block "overrides a guardrails content scan job"
  exit 0
fi
lefthook::names_content_job "${HOOK_JQ_FIELDS[3]}" && lcs_block "overrides a guardrails content scan job"
lefthook::names_content_job "${HOOK_JQ_FIELDS[4]}" && exit 0
[[ -f "$LCS_PATH" && -r "$LCS_PATH" ]] || exit 0
lefthook::names_content_job "$(<"$LCS_PATH")" &&
  lcs_block "changes a file that already overrides a guardrails content scan job; delete that entry first"
exit 0
