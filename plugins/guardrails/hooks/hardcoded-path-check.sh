#!/usr/bin/env bash

set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_HARDCODED_PATH_CHECK_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] || source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary hardcoded-path-check PreToolUse open 0 2
# shellcheck source=hook-json.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-path.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-path.sh" || exit 70
# shellcheck source=hook-git.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-git.sh" || exit 70
# shellcheck source=hook-stdin.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-output.sh" || exit 70
# shellcheck source=hook-telemetry.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-telemetry.sh" || exit 70

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$_HOOK_SELF/.." && pwd)}"
# shellcheck source=../lib/home-folder/home-folder.sh
source "$PLUGIN_ROOT/lib/home-folder/home-folder.sh" || exit 70

start=${EPOCHREALTIME:-}

hook::buffer_stdin_to INPUT || {
  rc=$?
  ((rc == 2)) && exit 2
  exit 0
}

hook::require jq "PreToolUse" guardrails "$INPUT"

hook::jq_fields "$INPUT" \
  '.tool_name' '.tool_input.file_path' \
  '.tool_input.content' '.tool_input.new_string' '.tool_input.new_source' \
  '.tool_input.path' '.tool_input.notebook_path' || exit 0

hpc_block_nul() {
  guard::refuse_nul
  exit 2
}

hpc_print_alternatives() {
  printf 'Use portable alternatives: ~/, $HOME, $(pwd), $TMPDIR, '
  printf 'git rev-parse --show-toplevel, or <placeholder> notation.\n'
}

hpc_find_to() {
  local __hpc_rc=0
  home_folder::find_to "$1" "$2" || __hpc_rc=$?
  ((__hpc_rc != HOME_FOLDER_NO_GITLEAKS)) || hook::require gitleaks "PreToolUse" guardrails "$INPUT"
  ((__hpc_rc == 0)) || exit 70
}

hpc_send_tel() {
  local labels_json='[]' data
  [[ -z "$3" ]] || labels_json='["home folder of one person"]'
  data=$(jq -n --arg file "$2" --argjson violations "$labels_json" \
    '{tool:"'"$TOOL"'",file:$file,violations:$violations}' 2>/dev/null) ||
    data='{"tool":"","file":"","violations":[]}'
  hook::emit_telemetry "hardcoded-path-check" "PreToolUse" "$1" "$start" "$data" "${CLAUDE_PROJECT_DIR:-}"
}

if ((HOOK_JQ_FIELDS_NUL)); then
  hpc_block_nul
fi

TOOL="${HOOK_JQ_FIELDS[0]}"

hpc_path_allowlisted() {
  case "$1" in
    *.claude/hooks/* | *.lefthook/*) return 0 ;;
    *.claude/projects/*) return 0 ;;
    *) return 1 ;;
  esac
}

hpc_mcp_lane() {
  local count=1 i path content violations="" first_offender="" found
  local single_path="${HOOK_JQ_FIELDS[5]}" single_content="${HOOK_JQ_FIELDS[2]}"

  if [[ "$TOOL" == *__push_files ]]; then
    hook::jq_fields "$INPUT" '.tool_input.files | length' || return 0
    count="${HOOK_JQ_FIELDS[0]}"
    [[ "$count" =~ ^[0-9]+$ ]] || return 0
  fi

  for ((i = 0; i < count; i++)); do
    if [[ "$TOOL" == *__push_files ]]; then
      hook::jq_fields "$INPUT" ".tool_input.files[$i].path" ".tool_input.files[$i].content" || continue
      path="${HOOK_JQ_FIELDS[0]}"
      content="${HOOK_JQ_FIELDS[1]}"
    else
      path="$single_path"
      content="$single_content"
    fi

    if ((HOOK_JQ_FIELDS_NUL)); then
      hpc_block_nul
    fi

    [[ -n "$path" && -n "$content" ]] || continue
    hpc_path_allowlisted "${path//\\//}" && continue

    hpc_find_to found "$content"
    [[ -n "$found" ]] || continue
    [[ -n "$first_offender" ]] || first_offender="$path"
    violations+="$path:"$'\n'"$found"$'\n'
  done

  [[ -n "$violations" ]] || return 0

  {
    printf 'Home folder of one person in content bound for GitHub:\n\n%s\n' "$violations"
    hpc_print_alternatives
  } >&2

  if [[ -n "$start" ]] && hook::telemetry_enabled; then
    hpc_send_tel blocked "$first_offender" "$violations"
  fi
  exit 2
}

case "$TOOL" in
  Write | Edit | NotebookEdit) ;;
  mcp__github__push_files | mcp__github__create_or_update_file | \
    mcp__plugin_*_github__push_files | mcp__plugin_*_github__create_or_update_file)
    hpc_mcp_lane
    exit 0
    ;;
  *) exit 0 ;;
esac

FILE="${HOOK_JQ_FIELDS[1]}"
[[ "$TOOL" == NotebookEdit && -n "${HOOK_JQ_FIELDS[6]}" ]] && FILE="${HOOK_JQ_FIELDS[6]}"
[[ -n "$FILE" ]] || exit 0

[[ -n "${CLAUDE_PROJECT_DIR:-}" ]] || exit 0

case "$TOOL" in
  Write) CONTENT="${HOOK_JQ_FIELDS[2]}" ;;
  Edit) CONTENT="${HOOK_JQ_FIELDS[3]}" ;;
  NotebookEdit) CONTENT="${HOOK_JQ_FIELDS[4]}" ;;
  *) exit 0 ;;
esac
[[ -n "$CONTENT" ]] || exit 0

if [[ -z "$start" ]] || ! hook::telemetry_enabled; then
  home_folder::may_hold "$CONTENT" || exit 0
fi

_scope_file=""
hook::normalize_path_to _scope_file "$FILE"
_scope_project=""
hook::normalize_path_to _scope_project "${CLAUDE_PROJECT_DIR}"
_scope_project="${_scope_project%/}"
case "$_scope_file" in
  "$_scope_project"/*) ;;
  *) exit 0 ;;
esac

hpc_path_allowlisted "${FILE//\\//}" && exit 0

{ _hpc_git="$(hook::git_untrusted -C "$CLAUDE_PROJECT_DIR" rev-parse --is-inside-work-tree)"; } 2>/dev/null
[[ "$_hpc_git" == "true" ]] || exit 0

if hook::git_untrusted -C "$CLAUDE_PROJECT_DIR" check-ignore -q "$FILE" 2>/dev/null; then
  exit 0
fi

emit_tel() {
  [[ -n "$start" ]] || return 0
  hook::telemetry_enabled || return 0
  local file_rel=""
  hook::repo_relative_path_to file_rel "$FILE" "${CLAUDE_PROJECT_DIR%/}"
  hpc_send_tel "$1" "$file_rel" "$2"
}

hpc_find_to VIOLATIONS "$CONTENT"
if [[ -n "$VIOLATIONS" ]]; then
  show_file="$FILE"
  [[ "$FILE" == "${CLAUDE_PROJECT_DIR%/}/"?* ]] && show_file="${FILE#"${CLAUDE_PROJECT_DIR%/}/"}"
  {
    printf 'Home folder of one person in %s:\n\n%s\n\n' "$show_file" "$VIOLATIONS"
    hpc_print_alternatives
  } >&2
  emit_tel "blocked" "$VIOLATIONS"
  exit 2
fi

emit_tel "ok" ""
exit 0
