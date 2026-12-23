#!/usr/bin/env bash

set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] || source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-lefthook-content-skip PreToolUse open 0 2
# shellcheck source=hook-json.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-stdin.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-output.sh" || exit 70
# shellcheck source=lefthook-content-skip.sh
source "$_HOOK_SELF/lefthook-content-skip.sh" || exit 70

hook::buffer_stdin_to INPUT || {
  rc=$?
  ((rc == 2)) && exit 2
  exit 0
}
hook::require jq "PreToolUse" guardrails "$INPUT"

jq_rc=0
hook::jq_fields "$INPUT" '.tool_name' '.tool_input.file_path' || jq_rc=$?
guard::payload_verdict "$jq_rc" || exit $(($? == 3 ? 0 : 2))

LCS_TOOL="${HOOK_JQ_FIELDS[0]}"
case "$LCS_TOOL" in
  Write | Edit) ;;
  *) exit 0 ;;
esac
LCS_PATH="${HOOK_JQ_FIELDS[1]}"
lefthook::is_local_config "$LCS_PATH" || exit 0

lcs_judge() {
  lefthook::config_skips_content "$2" || return 0
  printf '%s\n' "BLOCKED: this $LCS_TOOL $1 $LEFTHOOK_CONTENT_FOUND in $LCS_PATH. $LEFTHOOK_CONTENT_SKIP_MSG" >&2
  exit 2
}

if [[ "$LCS_TOOL" == Write ]]; then
  jq_rc=0
  hook::jq_fields "$INPUT" '.tool_input.content' || jq_rc=$?
  guard::payload_verdict "$jq_rc" || exit $(($? == 3 ? 0 : 2))
  lcs_judge puts "${HOOK_JQ_FIELDS[0]}"
  exit 0
fi

jq_rc=0
hook::jq_fields "$INPUT" '.tool_input.new_string' '.tool_input.old_string' || jq_rc=$?
guard::payload_verdict "$jq_rc" || exit $(($? == 3 ? 0 : 2))
LCS_NEW="${HOOK_JQ_FIELDS[0]}"
LCS_OLD="${HOOK_JQ_FIELDS[1]}"
LCS_TEXT=""
[[ -f "$LCS_PATH" && -r "$LCS_PATH" ]] && IFS= read -r -d '' LCS_TEXT <"$LCS_PATH"
LCS_TEXT="${LCS_TEXT//$'\r'/}"
if [[ -n "$LCS_OLD" && "$LCS_TEXT" == *"$LCS_OLD"* ]]; then
  LCS_TEXT=${LCS_TEXT//"$LCS_OLD"/"$LCS_NEW"}
else
  lcs_judge puts "$LCS_NEW"
fi
lcs_judge leaves "$LCS_TEXT"
exit 0
