#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_SETTINGS_WRITE_ASK_ENABLED:-true}" == "false" ]] && exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] || source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary settings-write-ask PreToolUse open 0 2
# shellcheck source=hook-json.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-path.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-path.sh" || exit 70
# shellcheck source=hook-stdin.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-output.sh" || exit 70

_swa_emit_deny() {
  local reason='guardrails: this edit changes settings for every future session, so it was refused. Do not retry it another way. If it is still needed, show the owner the file and the exact change so they can make it themselves.'
  hook::emit_document '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"'"$reason"'"}}'
  exit 0
}

hook::buffer_stdin_to INPUT 2>/dev/null || exit 0
if ! hook::jq_fields "$INPUT" '.tool_name' '.tool_input.file_path' '.tool_input.notebook_path' '.cwd'; then
  if ! { hook::_fast_fields_supported && hook::_fast_fields "$INPUT" '.tool_name' '.tool_input.file_path' '.tool_input.notebook_path' '.cwd'; }; then
    if ! command -v jq >/dev/null 2>&1; then
      _swa_fb_path=""
      if hook::_fast_file_path_to _swa_fb_path "$INPUT"; then
        hook::normalize_path_to _swa_fb_path "$_swa_fb_path"
        _swa_fb_re='/(settings(\.local)?\.json|managed-settings(\.d/[^/]+)?\.json)$'
        [[ "${_swa_fb_path,,}" =~ $_swa_fb_re ]] && _swa_emit_deny
      else
        _swa_raw_low="${INPUT,,}"
        if [[ "$_swa_raw_low" == *settings.json* || "$_swa_raw_low" == *settings.local.json* || "$_swa_raw_low" == *managed-settings* ]]; then
          _swa_emit_deny
        fi
      fi
    fi
    exit 0
  fi
fi

_swa_tool="${HOOK_JQ_FIELDS[0]}"
case "$_swa_tool" in
  Write | Edit | NotebookEdit) ;;
  *) exit 0 ;;
esac

_swa_slash_to() {
  local s="$2"
  hook::normalize_path_to s "$s"
  while [[ "$s" == */ ]]; do s="${s%/}"; done
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32)
      if [[ "$s" =~ ^/([A-Za-z])(/.*)?$ ]]; then
        s="${BASH_REMATCH[1]}:${BASH_REMATCH[2]}"
      fi
      ;;
    *) ;;
  esac
  printf -v "$1" '%s' "$s"
}

_swa_raw_target="${HOOK_JQ_FIELDS[1]:-${HOOK_JQ_FIELDS[2]}}"
[[ -n "$_swa_raw_target" ]] || exit 0
_swa_slash_to _swa_target "$_swa_raw_target"
[[ -n "$_swa_target" ]] || exit 0

_swa_low="${_swa_target,,}"
_swa_re='/(settings(\.local)?\.json|managed-settings(\.d/[^/]+)?\.json)$'
[[ "$_swa_low" =~ $_swa_re ]] || exit 0

_swa_name="${BASH_REMATCH[1]}"
_swa_dir="${_swa_low:0:${#_swa_low}-${#_swa_name}-1}"

_swa_is_dir() {
  local want
  _swa_slash_to want "$1"
  [[ -n "$want" && "$_swa_dir" == "${want,,}" ]]
}

_swa_at_root() {
  [[ -n "$1" ]] && _swa_is_dir "$1/.claude"
}

_swa_local_root_to() {
  local out top common
  out=$(git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null \
    -C "$2" rev-parse --path-format=absolute --show-toplevel --git-common-dir 2>/dev/null) || {
    printf -v "$1" ''
    return 0
  }
  out="${out//$'\r'/}"
  top="${out%%$'\n'*}"
  common="${out#*$'\n'}"
  _swa_slash_to top "$top"
  _swa_slash_to common "$common"
  if [[ "${common,,}" == */.git ]]; then
    printf -v "$1" '%s' "${common:0:${#common}-5}"
  else
    printf -v "$1" '%s' "$top"
  fi
}

_swa_live=0
_swa_home=""
_swa_slash_to _swa_home "${HOME:-}"
_swa_userprofile=""
_swa_slash_to _swa_userprofile "${USERPROFILE:-}"
_swa_config_dir=""
_swa_slash_to _swa_config_dir "${CLAUDE_CONFIG_DIR:-}"

if [[ "$_swa_name" == settings.json ]]; then
  if [[ -n "$_swa_config_dir" ]]; then
    _swa_is_dir "$_swa_config_dir" && _swa_live=1
  else
    { [[ -n "$_swa_home" ]] && _swa_is_dir "$_swa_home/.claude"; } && _swa_live=1
    { [[ -n "$_swa_userprofile" ]] && _swa_is_dir "$_swa_userprofile/.claude"; } && _swa_live=1
  fi
fi
if ((! _swa_live)); then
  if [[ "$_swa_name" == managed* ]]; then
    _swa_pf=""
    _swa_slash_to _swa_pf "${PROGRAMFILES:-}"
    [[ -n "$_swa_pf" ]] || _swa_pf='C:/Program Files'
    for _swa_md in '/Library/Application Support/ClaudeCode' '/etc/claude-code' "$_swa_pf/ClaudeCode"; do
      if _swa_is_dir "$_swa_md"; then
        _swa_live=1
        break
      fi
    done
  else
    _swa_proj=""
    _swa_cwd=""
    _swa_slash_to _swa_proj "${CLAUDE_PROJECT_DIR:-}"
    _swa_slash_to _swa_cwd "${HOOK_JQ_FIELDS[3]}"
    if _swa_at_root "$_swa_proj" || _swa_at_root "$_swa_cwd"; then
      _swa_live=1
    elif [[ "$_swa_name" == *local* && -n "$_swa_cwd" ]]; then
      _swa_git_root=""
      _swa_local_root_to _swa_git_root "$_swa_cwd"
      _swa_at_root "$_swa_git_root" && _swa_live=1
    fi
  fi
fi

((_swa_live)) || exit 0

_swa_emit_deny
