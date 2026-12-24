# GENERATED from lib/hook-lifecycle.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

[[ -n "${_HOOK_UTILS_LOADED:-}" || -n "${_HOOK_LIFECYCLE_LOADED:-}" ]] && return 0
readonly _HOOK_LIFECYCLE_LOADED=1

if ! declare -F hook::jq_fields >/dev/null 2>&1; then
  # shellcheck source=hook-json.sh
  source "${BASH_SOURCE[0]%/*}/hook-json.sh"
fi
if ! declare -F hook::repo_relative_path_to >/dev/null 2>&1; then
  # shellcheck source=hook-path.sh
  source "${BASH_SOURCE[0]%/*}/hook-path.sh"
fi
if ! declare -F hook::repo_root_to >/dev/null 2>&1; then
  # shellcheck source=hook-git.sh
  source "${BASH_SOURCE[0]%/*}/hook-git.sh"
fi
if ! declare -F hook::buffer_stdin_to >/dev/null 2>&1; then
  # shellcheck source=hook-stdin.sh
  source "${BASH_SOURCE[0]%/*}/hook-stdin.sh"
fi
if ! declare -F hook::read_file_path_to >/dev/null 2>&1; then
  # shellcheck source=hook-file-path.sh
  source "${BASH_SOURCE[0]%/*}/hook-file-path.sh"
fi
if ! declare -F hook::emit_channels >/dev/null 2>&1; then
  # shellcheck source=hook-output.sh
  source "${BASH_SOURCE[0]%/*}/hook-output.sh"
fi
if ! declare -F hook::emit_telemetry >/dev/null 2>&1; then
  # shellcheck source=hook-telemetry.sh
  source "${BASH_SOURCE[0]%/*}/hook-telemetry.sh"
fi

# shellcheck disable=SC2034 # false-positive: the caller's contract: the globals set here are read by the hook
hook::begin() {
  local __hu_bg_relative=0 __hu_bg_unscoped=0 __hu_bg_notebook=0
  local __hu_bg_root_fn="" __hu_bg_prejq_fn=""
  while (($#)); do
    case "$1" in
      --relative) __hu_bg_relative=1 ;;
      --no-membership) __hu_bg_unscoped=1 ;;
      --notebook) __hu_bg_notebook=1 ;;
      --repo-root)
        __hu_bg_root_fn="$2"
        shift
        ;;
      --pre-jq)
        __hu_bg_prejq_fn="$2"
        shift
        ;;
      *) break ;;
    esac
    shift
  done
  local __hu_bg_plugin="$1" __hu_bg_event="$2"
  shift 2
  HOOK_PLUGIN="$__hu_bg_plugin"
  HOOK_EVENT="$__hu_bg_event"

  # EPOCHREALTIME is new in bash 5.0, so older bash leaves it unset under set -u:
  # https://cgit.git.savannah.gnu.org/cgit/bash.git/plain/NEWS
  start=${EPOCHREALTIME:-}

  hook::buffer_stdin_to INPUT || exit 0

  RAW_FILE=""
  hook::raw_file_path_to RAW_FILE "$INPUT" || :
  if [[ -z "$RAW_FILE" ]] && ((__hu_bg_notebook)); then
    RAW_FILE=$(hook::raw_notebook_path "$INPUT") || RAW_FILE=""
  fi
  [[ -n "$RAW_FILE" ]] || exit 0
  if (($#)); then
    hook::path_matches "${RAW_FILE//\\\\/\\}" "$@" || exit 0
  fi

  [[ -n "$__hu_bg_prejq_fn" ]] && "$__hu_bg_prejq_fn" "$RAW_FILE"

  hook::require jq "$__hu_bg_event" "$__hu_bg_plugin" "$INPUT"

  if ((__hu_bg_notebook)) && hook::raw_notebook_path "$INPUT" >/dev/null; then
    local __hu_bg_normalized
    __hu_bg_normalized=$(printf '%s' "$INPUT" | jq -c '
      if ((.tool_input.file_path // "") == "") and ((.tool_input.notebook_path // "") != "")
      then .tool_input.file_path = .tool_input.notebook_path
      else . end' 2>/dev/null) &&
      [[ -n "$__hu_bg_normalized" ]] && INPUT="$__hu_bg_normalized"
  fi

  local HOOK_READ_FILE_PATH_UNSCOPED="$__hu_bg_unscoped"
  FILE=""
  hook::read_file_path_to FILE "$INPUT" || exit 0
  if (($#)); then
    hook::path_matches "$FILE" "$@" || exit 0
  fi

  FILE_BASE="${FILE##*/}"
  FILE_BASE="${FILE_BASE##*\\}"
  FILE_DIR="${FILE%/*}"
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32) FILE_DIR="${FILE%[/\\]*}" ;;
    *) ;;
  esac
  [[ "$FILE_DIR" == "$FILE" ]] && FILE_DIR=.
  [[ -n "$FILE_DIR" ]] || FILE_DIR=/
  [[ "$FILE_DIR" == [A-Za-z]: ]] && FILE_DIR+="${FILE:2:1}"

  REPO_ROOT=""
  if [[ -n "$__hu_bg_root_fn" ]]; then
    "$__hu_bg_root_fn" REPO_ROOT "$FILE_DIR"
  else
    hook::repo_root_to REPO_ROOT "$FILE_DIR"
  fi

  TOOL=""
  FILE_REL="$FILE"
  FILE_REL_DEGRADED=0
  local __hu_bg_telemetry=0
  hook::telemetry_enabled && __hu_bg_telemetry=1
  if ((__hu_bg_relative || __hu_bg_telemetry)); then
    FILE_REL=""
    hook::repo_relative_path_to FILE_REL "$FILE" "$REPO_ROOT" || FILE_REL_DEGRADED=1
  fi
  if ((__hu_bg_telemetry)); then
    hook::jq_fields "$INPUT" '.tool_name' && TOOL="${HOOK_JQ_FIELDS[0]}"
  fi
  return 0
}

hook::finish() {
  local __hu_fi_ctx="" __hu_fi_msg="" __hu_fi_disclose="" __hu_fi_changed=""
  local __hu_fi_changed_set=0 __hu_fi_id="${HOOK_PLUGIN:-}"
  while (($#)); do
    case "$1" in
      --context)
        __hu_fi_ctx="$2"
        shift
        ;;
      --message)
        __hu_fi_msg="$2"
        shift
        ;;
      --disclose)
        __hu_fi_disclose="$2"
        shift
        ;;
      --changed)
        __hu_fi_changed="$2"
        __hu_fi_changed_set=1
        shift
        ;;
      --id)
        __hu_fi_id="$2"
        shift
        ;;
      *) break ;;
    esac
    shift
  done
  local __hu_fi_status="$1"
  shift

  local __hu_fi_sysmsg=""
  if declare -F hook::rewrite_take_disclosure >/dev/null 2>&1; then
    hook::rewrite_take_disclosure "" "$__hu_fi_disclose"
    # shellcheck disable=SC2154 # false-positive: the take's two outputs, assigned in rewrite-guard.sh
    __hu_fi_sysmsg="$HOOK_REWRITE_MESSAGE"
    ((__hu_fi_changed_set)) || __hu_fi_changed="${HOOK_REWRITE_CHANGED:-}"
  fi
  if [[ -n "$__hu_fi_msg" ]]; then
    [[ -n "$__hu_fi_sysmsg" ]] && __hu_fi_sysmsg+=$'\n'
    __hu_fi_sysmsg+="$__hu_fi_msg"
  fi

  if [[ -n "${start:-}" ]] && hook::telemetry_enabled; then
    local __hu_fi_data=""
    hook::data_json_to __hu_fi_data "${TOOL:-}" "${FILE_REL:-}" "$__hu_fi_changed" "$@"
    hook::emit_telemetry "$__hu_fi_id" "${HOOK_EVENT:-}" "$__hu_fi_status" \
      "$start" "$__hu_fi_data" "${REPO_ROOT:-}"
  fi

  hook::emit_channels "${HOOK_EVENT:-}" "$__hu_fi_ctx" "$__hu_fi_sysmsg"
  exit 0
}
