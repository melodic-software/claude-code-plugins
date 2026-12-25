# shellcheck shell=bash

[[ -n "${_GUARDRAILS_GUARD_REQUIRES_LOADED:-}" ]] && return 0
_GUARDRAILS_GUARD_REQUIRES_LOADED=1

_GUARD_REQUIRES_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_GUARD_REQUIRES_DIR" == "${BASH_SOURCE[0]}" ]] && _GUARD_REQUIRES_DIR=.

# shellcheck disable=SC2034 # false-positive: read by run-guards.test.sh, which checks both projections against it
declare -A GUARD_FIELDS=(
  ["run-guards"]='.tool_name .tool_input.command'
  ["block-body-format-violation"]='.tool_input.command .tool_name .cwd'
  ["block-cd-prefix"]='.tool_input.command .tool_name .cwd'
  ["block-convention-violation"]='.tool_input.command .tool_name .cwd'
  ["block-credential-read"]='.tool_input.command'
  ["block-cross-domain"]='.tool_input.command .tool_name .cwd'
  ["block-dangerous-git"]='.tool_input.command .cwd .tool_name'
  ["block-semicolon-chain"]='.tool_input.command .tool_name'
  ["block-remote-exec"]='.tool_input.command .tool_name'
  ["block-fix-request-post"]='.tool_input.command .tool_name .cwd'
  ["block-github-post-content"]='.tool_input.command .tool_name .cwd'
  ["block-exported-msys-pathconv"]='.tool_input.command .tool_name'
  ["block-foreground-wait"]='.tool_input.command .tool_name'
  ["block-main-checkout-edit"]='.tool_name .tool_input.file_path .tool_input.notebook_path'
  ["block-lefthook-content-skip"]='.tool_name .tool_input.file_path .tool_input.content .tool_input.new_string'
  ["block-pr-poller"]='.tool_input.command .tool_name'
  ["block-lane-pr-disable-auto"]='.tool_input.command .tool_name .cwd'
  ["block-no-verify"]='.tool_input.command .tool_name'
  ["block-noncanonical-commit"]='.tool_input.command .cwd .tool_name'
  ["block-root-delete-target"]='.tool_input.command .tool_name .cwd'
  ["merge-guard"]='.tool_input.command .tool_name .cwd'
  ["block-windows-drive-tmp"]='.tool_input.command .tool_name .tool_input.file_path .tool_input.notebook_path'
  ["cli-flag-verify"]='.tool_name .tool_input.new_string .tool_input.content'
  ["hardcoded-path-check"]='.tool_name .tool_input.file_path .tool_input.content .tool_input.new_string .tool_input.new_source .tool_input.path .tool_input.notebook_path'
  ["secret-pattern-detection"]='.tool_name .tool_input.file_path .tool_input.content .tool_input.new_string .tool_input.new_source .tool_input.path .tool_input.notebook_path'
  ["settings-write-ask"]='.tool_name .tool_input.file_path .tool_input.notebook_path .cwd'
  ["skill-reference-verify"]='.tool_name .tool_input.new_string .tool_input.content'
  ["stale-path-verify"]='.tool_name .tool_input.new_string .tool_input.content'
  ["warn-plugin-cache-walk"]='.tool_input.command'
)

# shellcheck disable=SC2034 # false-positive: read by run-guards.test.sh, which checks both projections against it
declare -A GUARD_FIELDS_UNPRIMED=(
  ["block-body-format-violation"]=$'.tool_input.body\n.tool_input.owner\n.tool_input.repo\n.tool_input.method'
  ["block-fix-request-post"]=$'.tool_input.body\n.tool_input.comments'
  ["block-lefthook-content-skip"]='.tool_input.old_string'
  ["block-foreground-wait"]=$'.tool_input.run_in_background // false | tostring\n.hook_event_name'
  ["block-root-delete-target"]=$'.scratchpad_dir\n.session_id'
  ["merge-guard"]=$'.tool_input.owner\n.tool_input.repo\n.tool_input.pullNumber'
  ["hardcoded-path-check"]='.tool_input.files | length'
  ["secret-pattern-detection"]='.tool_input.files | length'
  ["skill-reference-verify"]='.tool_input.replace_all // false | tostring'
  ["stale-path-verify"]='.tool_input.replace_all // false | tostring'
)

declare -A GUARD_LIBS=(
  ["block-convention-violation"]='lib/powershell/ps-command.sh'
  ["block-dangerous-git"]='lib/powershell/ps-command.sh'
  ["block-no-verify"]='lib/powershell/ps-command.sh'
  ["block-noncanonical-commit"]='lib/powershell/ps-command.sh'
  ["merge-guard"]='lib/powershell/ps-command.sh'
)

guard::require_libs() {
  local __gr_name="${1:-${BASH_SOURCE[1]##*/}}"
  local __gr_key="${__gr_name%.sh}"
  local __gr_decl="${GUARD_LIBS[$__gr_key]-}"
  [[ -n "$__gr_decl" ]] || return 0
  local -a __gr_libs=()
  read -r -a __gr_libs <<<"$__gr_decl"
  local __gr_lib
  for __gr_lib in "${__gr_libs[@]}"; do
    guard::require_lib "$__gr_lib"
  done
}

declare -A _GUARD_LIB_LOADED=()
guard::require_lib() {
  [[ -n "${_GUARD_LIB_LOADED[$1]+x}" ]] && return 0
  _GUARD_LIB_LOADED[$1]=1
  # shellcheck source=../lib/powershell/ps-command.sh
  source "${CLAUDE_PLUGIN_ROOT:-$_GUARD_REQUIRES_DIR/..}/$1"
}

guard::ps_reduce_command() {
  local __gpr_mode="$1" __gpr_allowed="$2" __gpr_refuse="$3" __gpr_attempts=0 __gpr_rc __gpr_trigger
  while :; do
    ps::classify_git_command "${TOOL_NAME-}" "$COMMAND" "$__gpr_mode"
    __gpr_rc=$?
    ((__gpr_rc == 2)) || break
    if ((${PS_REDUCTION_UNTRUSTED:-0})); then
      PS_SINK_TRIGGER="${PS_REDUCTION_UNTRUSTED_REASON:-herestring-comment-char}"
      guard::pass_unread "PowerShell, $PS_SINK_TRIGGER" "$COMMAND"
      "$__gpr_refuse" "$COMMAND"
      emit_tel "blocked" "powershell-unparsable-${PS_SINK_TRIGGER}"
      exit 2
    fi
    if ((__gpr_attempts > 4)); then
      guard::pass_unread "PowerShell, more than five constructs it cannot tokenize" "$COMMAND"
      ps::print_sink_budget_message
      emit_tel "blocked" "powershell-unparsable-budget-exhausted"
      exit 2
    fi
    __gpr_trigger="${PS_SINK_TRIGGER:-unknown}"
    if ! "$__gpr_allowed" "ps-unparsable-$__gpr_trigger"; then
      guard::pass_unread "PowerShell, $__gpr_trigger" "$COMMAND"
      "$__gpr_refuse" "$COMMAND"
      emit_tel "blocked" "powershell-unparsable-$__gpr_trigger"
      exit 2
    fi
    ps::blank_sink_opaque_regions "$COMMAND" "$__gpr_trigger"
    COMMAND="${PS_SAFE_COMMAND-}"
    if [[ -z "${COMMAND//[[:space:]]/}" ]]; then
      emit_tel "ok" ""
      exit 0
    fi
    __gpr_attempts=$((__gpr_attempts + 1))
  done
  ((__gpr_rc == 1)) && exit 0
  COMMAND="${PS_SAFE_COMMAND-}"
}
