#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_ROOT_DELETE_TARGET_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] || source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-root-delete-target PreToolUse open 0 2
# shellcheck source=hook-json.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-path.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-path.sh" || exit 70
# shellcheck source=hook-shell-words.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-shell-words.sh" || exit 70
# shellcheck source=hook-bash-parse.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-bash-parse.sh" || exit 70
# shellcheck source=hook-stdin.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-output.sh" || exit 70
# shellcheck source=hook-telemetry.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-telemetry.sh" || exit 70
# shellcheck source=refuse.sh
source "$_HOOK_SELF/refuse.sh" || exit 70

start=${EPOCHREALTIME:-}

hook::buffer_stdin_to INPUT || {
  rc=$?
  ((rc == 2)) && exit 2
  exit 0
}

hook::require_jq_blocking "guardrails-block-root-delete-target" "block_root_delete_target_enabled"

jq_rc=0
hook::jq_fields "$INPUT" '.tool_input.command' '.tool_name' || jq_rc=$?
guard::payload_verdict "$jq_rc" || exit $(($? == 3 ? 0 : 2))

COMMAND="${HOOK_JQ_FIELDS[0]}"
TOOL_NAME="${HOOK_JQ_FIELDS[1]:-Bash}"
PAYLOAD_CWD=""
RDT_CWD_NUL=0

[[ "$TOOL_NAME" == "Bash" || "$TOOL_NAME" == "PowerShell" ]] || exit 0

if [[ "$TOOL_NAME" == "PowerShell" && ("$INPUT" == *'\r'* || "$INPUT" == *'\u000'[dD]*) ]]; then
  rdt_bs=$'\\'
  rdt_cr="${rdt_bs}r" rdt_lf="${rdt_bs}n"
  rdt_in="${INPUT//"$rdt_bs$rdt_bs"/$'\001'}"
  rdt_in="${rdt_in//"${rdt_bs}u000"[dD]/"$rdt_cr"}"
  rdt_in="${rdt_in//"${rdt_bs}u000"[aA]/"$rdt_lf"}"
  rdt_in="${rdt_in//"$rdt_cr$rdt_lf"/"$rdt_lf"}"
  rdt_in="${rdt_in//"$rdt_cr"/"$rdt_lf"}"
  rdt_in="${rdt_in//$'\001'/"$rdt_bs$rdt_bs"}"
  if [[ "$rdt_in" != "$INPUT" ]] && hook::jq_fields "$rdt_in" '.tool_input.command'; then
    COMMAND="${HOOK_JQ_FIELDS[0]}"
  fi
fi
HOOK_REFUSE_COMMAND="$COMMAND"

[[ -n "$COMMAND" ]] || exit 0

MAX_COMMAND_LEN=16384
RDT_VIEW="$COMMAND"
rdt_ix_soft=0
if [[ "$TOOL_NAME" == "Bash" ]]; then
  # shellcheck source=quoted-text.sh
  source "$_HOOK_SELF/quoted-text.sh" || exit 70
  qt::read "$COMMAND"
  RDT_VIEW="$QT_VIEW"
  COMMAND="$QT_SHELL"
fi
MAX_SUBST_DEPTH=32
MAX_SEGMENT_DEPTH=24
MAX_SEGMENTS=1024
RDT_DEADLINE=25
RDT_DEADLINE_ABS=50

rdt_emit_tel() { guard::emit_subject_tel block-root-delete-target "$@"; }

rdt_block() {
  if ((rdt_ix_soft)); then
    case "$1" in
      interp-unplaceable | bare-variable | unplaceable | empty-operand | brace | pipeline-target | pipeline-feed | bodies-too-long) return 0 ;;
      *) ;;
    esac
  fi
  # shellcheck source=block-root-delete-target-messages.sh
  source "$_HOOK_SELF/block-root-delete-target-messages.sh" || exit 70
  rdt_block "$@"
}

if ((${#COMMAND} > MAX_COMMAND_LEN || ${#RDT_VIEW} > 4 * MAX_COMMAND_LEN)); then
  rdt_block "too-long"
fi

if [[ "$TOOL_NAME" == "PowerShell" ]]; then
  rdt_ps_pre="${COMMAND,,}"
  case "$rdt_ps_pre" in
    *rm* | *remove-item* | *erase* | *cmd* | *rd* | *del* | *robocopy* | *frombase64* | *pwsh* | *powershell* | \
      *move* | *mv* | *clear-content* | *set-content*) ;;
    *unlink* | *rsync* | *worktree* | *truncate* | *shred* | *of=* | *base64* | *base32* | *basenc* | *xxd*) ;;
    *) [[ "$rdt_ps_pre" =~ (^|[^[:alnum:]_])(ri|mi|clc)([^[:alnum:]_]|$) ]] || exit 0 ;;
  esac
else
  case "${RDT_VIEW,,}" in
    *rm* | *-delete* | *.delete* | *unlink* | *rsync* | *robocopy* | *worktree* | *remove* | *mv* | *truncate* | \
      *shred* | *of=* | *base64* | *base32* | *basenc* | *xxd* | *cmd*rd* | *cmd*del* | *cmd*erase*) ;;
    *) exit 0 ;;
  esac
fi

if hook::jq_fields "$INPUT" '.cwd'; then
  if ((HOOK_JQ_FIELDS_NUL)); then
    RDT_CWD_NUL=1
  else
    PAYLOAD_CWD="${HOOK_JQ_FIELDS[0]:-}"
  fi
fi

rdt_read_scratchpad_to() {
  printf -v "$1" '%s' ""
  if hook::jq_fields "$INPUT" '.scratchpad_dir'; then
    ((HOOK_JQ_FIELDS_NUL)) && rdt_block "nul-field" "scratchpad_dir"
    printf -v "$1" '%s' "${HOOK_JQ_FIELDS[0]:-}"
  fi
}

rdt_read_session_id_to() {
  printf -v "$1" '%s' ""
  if hook::jq_fields "$INPUT" '.session_id' && ((HOOK_JQ_FIELDS_NUL == 0)); then
    printf -v "$1" '%s' "${HOOK_JQ_FIELDS[0]:-}"
  fi
}

rdt_winmap_run() {
  command -v cygpath >/dev/null 2>&1 || return 0
  rdt_winmap_with_cygpath "$@"
}

rdt_load_bash_core() {
  # shellcheck source=block-root-delete-target-deleters.sh
  source "$_HOOK_SELF/block-root-delete-target-deleters.sh" || exit 70
  # shellcheck source=block-root-delete-target-launchers.sh
  source "$_HOOK_SELF/block-root-delete-target-launchers.sh" || exit 70
  # shellcheck source=block-root-delete-target-bash-segment.sh
  source "$_HOOK_SELF/block-root-delete-target-bash-segment.sh" || exit 70
  # shellcheck source=block-root-delete-target-bash-feeds.sh
  source "$_HOOK_SELF/block-root-delete-target-bash-feeds.sh" || exit 70
  # shellcheck source=block-root-delete-target-bash-subst.sh
  source "$_HOOK_SELF/block-root-delete-target-bash-subst.sh" || exit 70
  # shellcheck source=block-root-delete-target-text.sh
  source "$_HOOK_SELF/block-root-delete-target-text.sh" || exit 70
}

rdt_load_links() {
  # shellcheck source=block-root-delete-target-links.sh
  source "$_HOOK_SELF/block-root-delete-target-links.sh" || exit 70
}

rdt_load_interp() {
  # shellcheck source=block-root-delete-target-interp-lex.sh
  source "$_HOOK_SELF/block-root-delete-target-interp-lex.sh" || exit 70
  # shellcheck source=block-root-delete-target-interp-eval.sh
  source "$_HOOK_SELF/block-root-delete-target-interp-eval.sh" || exit 70
  # shellcheck source=block-root-delete-target-interp-names.sh
  source "$_HOOK_SELF/block-root-delete-target-interp-names.sh" || exit 70
}

# shellcheck source=block-root-delete-target-state.sh
source "$_HOOK_SELF/block-root-delete-target-state.sh" || exit 70
# shellcheck source=block-root-delete-target-paths.sh
source "$_HOOK_SELF/block-root-delete-target-paths.sh" || exit 70
# shellcheck source-path=SCRIPTDIR source=block-root-delete-target-flow.sh
source "$_HOOK_SELF/block-root-delete-target-flow.sh" || exit 70
# shellcheck source=block-root-delete-target-operands.sh
source "$_HOOK_SELF/block-root-delete-target-operands.sh" || exit 70
# shellcheck source=block-root-delete-target-win-cmd.sh
source "$_HOOK_SELF/block-root-delete-target-win-cmd.sh" || exit 70

rdt_init_state
rdt_init_lit
rdt_init_ps_lit

PAYLOAD_CWD="${PAYLOAD_CWD//\\//}"
if ((RDT_CWD_NUL)); then
  RDT_ARM=1
  RDT_ORIGINS=("/")
elif rdt_is_abs "$PAYLOAD_CWD"; then
  RDT_ARM=1
  _rdt_origin=""
  rdt_lex_to _rdt_origin "$PAYLOAD_CWD"
  RDT_ORIGINS=("$_rdt_origin")
fi
if [[ "$TOOL_NAME" == "PowerShell" ]]; then
  # shellcheck source=block-root-delete-target-ps-cmdlets.sh
  source "$_HOOK_SELF/block-root-delete-target-ps-cmdlets.sh" || exit 70
  # shellcheck source=block-root-delete-target-ps-shells.sh
  source "$_HOOK_SELF/block-root-delete-target-ps-shells.sh" || exit 70
  # shellcheck source=block-root-delete-target-ps-walk.sh
  source "$_HOOK_SELF/block-root-delete-target-ps-walk.sh" || exit 70
  rdt_ps_walk "$COMMAND"
else
  rdt_load_bash_core
  rdt_text=$COMMAND
  if [[ "$COMMAND" == "$HOOK_BPS_ZSH_FOR" ]]; then
    rdt_zsh_mark='[^[:space:];&|()<>$=]\(|\\.\(|\$\{#?[^]A-Za-z0-9_#!?@*$}-]|\$\{#?\$[{(]|:#|\$[=^~+]'
    [[ -n "$HOOK_BPS_ZSH_AS" || "$COMMAND" != *'$('* || ! "$COMMAND" =~ $rdt_zsh_mark ]] ||
      hook::bash_parse_segments_shfmt "$COMMAND" : 1 || :
    rdt_text=${HOOK_BPS_ZSH_AS:-$COMMAND}
  fi
  rdt_in_subst=1
  rdt_scan_substitutions "$rdt_text"
  rdt_in_subst=0
  ((RDT_ARM == 0)) || rdt_start_in_first_folder
  rdt_parse "$COMMAND"
  rdt_text_bodies
fi
if ((${#RDT_P_TEXT[@]})); then
  # shellcheck source=block-root-delete-target-resolve.sh
  source "$_HOOK_SELF/block-root-delete-target-resolve.sh" || exit 70
  # shellcheck source=block-root-delete-target-judge-tree.sh
  source "$_HOOK_SELF/block-root-delete-target-judge-tree.sh" || exit 70
  # shellcheck source=block-root-delete-target-judge.sh
  source "$_HOOK_SELF/block-root-delete-target-judge.sh" || exit 70
  rdt_judge_rc=0
  (rdt_judge_pending) >&2 || rdt_judge_rc=$?
  ((rdt_judge_rc == 2)) && exit 2
  ((rdt_judge_rc == 0)) || rdt_block "judge-error"
fi

rdt_emit_tel "ok" ""
exit 0
