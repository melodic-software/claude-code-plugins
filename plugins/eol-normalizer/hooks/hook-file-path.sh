# GENERATED from lib/hook-file-path.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

[[ -n "${_HOOK_UTILS_LOADED:-}" || -n "${_HOOK_FILE_PATH_LOADED:-}" ]] && return 0
readonly _HOOK_FILE_PATH_LOADED=1

if ! declare -F hook::_fast_file_path_to >/dev/null 2>&1; then
  # shellcheck source=hook-json.sh
  source "${BASH_SOURCE[0]%/*}/hook-json.sh"
fi
if ! declare -F hook::normalize_path_to >/dev/null 2>&1; then
  # shellcheck source=hook-path.sh
  source "${BASH_SOURCE[0]%/*}/hook-path.sh"
fi
if ! declare -F hook::in_git_working_tree >/dev/null 2>&1; then
  # shellcheck source=hook-git.sh
  source "${BASH_SOURCE[0]%/*}/hook-git.sh"
fi

hook::raw_file_path_to() {
  [[ "$2" =~ \"file_path\"[[:space:]]*:[[:space:]]*\"(([^\"\\]|\\.)*)\" ]] || return 1
  [[ -n "${BASH_REMATCH[1]}" ]] || return 1
  printf -v "$1" '%s' "${BASH_REMATCH[1]}"
}

hook::raw_file_path() {
  local __hu_raw
  hook::raw_file_path_to __hu_raw "$1" || return 1
  printf '%s' "$__hu_raw"
}

hook::raw_notebook_path() {
  [[ "$1" =~ \"notebook_path\"[[:space:]]*:[[:space:]]*\"(([^\"\\]|\\.)*)\" ]] || return 1
  [[ -n "${BASH_REMATCH[1]}" ]] || return 1
  printf '%s' "${BASH_REMATCH[1]}"
}

hook::read_file_path() {
  local -a __hu_chunks=()
  local __hu_chunk="" __hu_out=""
  while IFS= read -r -d '' __hu_chunk; do
    __hu_chunks+=("$__hu_chunk")
    __hu_chunk=""
  done
  __hu_chunks+=("$__hu_chunk")
  hook::read_file_path_to __hu_out "${__hu_chunks[@]}" || return 1
  printf '%s' "$__hu_out"
}

hook::read_file_path_to() {
  hook::read_file_path_uncached_to "$@"
}

hook::read_file_path_uncached_to() {
  local __hu_rf_dest="$1" __hu_rf_file="" __hu_rf_mode=2
  shift
  if (($# == 1)); then
    __hu_rf_mode=0
    hook::_fast_file_path_to __hu_rf_file "$1" || __hu_rf_mode=$?
  fi
  case "$__hu_rf_mode" in
    0) ;;
    1) return 1 ;;
    *)
      __hu_rf_file=$(hook::_print_nul_joined "$@" | jq -r '(.tool_input.file_path // empty) | gsub("\r";"")' 2>/dev/null)
      ;;
  esac
  [[ -n "$__hu_rf_file" ]] || return 1
  [[ -f "$__hu_rf_file" ]] || return 1
  if [[ "${HOOK_READ_FILE_PATH_UNSCOPED:-0}" == 1 ]]; then
    printf -v "$__hu_rf_dest" '%s' "$__hu_rf_file"
    return 0
  fi
  if [[ -n "${CLAUDE_PROJECT_DIR:-}" ]]; then
    local __hu_rf_norm_file __hu_rf_norm_project __hu_rf_phys_file __hu_rf_phys_project
    local __hu_rf_file_resolved=0 __hu_rf_project_resolved=0
    hook::_temp_root_candidates
    hook::_physical_prime "$__hu_rf_file" "${CLAUDE_PROJECT_DIR}" ${_HOOK_TEMP_CANDS[@]+"${_HOOK_TEMP_CANDS[@]}"}
    hook::_physical_cached_to __hu_rf_phys_file "$__hu_rf_file" && __hu_rf_file_resolved=1
    hook::_phys_cache_forget "$__hu_rf_file"
    hook::_physical_cached_to __hu_rf_phys_project "${CLAUDE_PROJECT_DIR}" && __hu_rf_project_resolved=1
    hook::normalize_path_to __hu_rf_norm_file "$__hu_rf_phys_file"
    hook::normalize_path_to __hu_rf_norm_project "$__hu_rf_phys_project"
    __hu_rf_norm_project="${__hu_rf_norm_project%/}"
    if [[ "$__hu_rf_norm_file" != "$__hu_rf_norm_project" && "$__hu_rf_norm_file" != "$__hu_rf_norm_project"/* ]]; then
      return 1
    fi
    local __hu_rf_file_in_temp=0
    _HOOK_UTR_TARGET_PHYSICAL=$__hu_rf_file_resolved
    hook::under_temp_root "$__hu_rf_norm_file" && __hu_rf_file_in_temp=1
    _HOOK_UTR_TARGET_PHYSICAL=0
    if ((__hu_rf_file_in_temp)); then
      local __hu_rf_project_in_temp=0
      _HOOK_UTR_TARGET_PHYSICAL=$__hu_rf_project_resolved
      hook::under_temp_root "$__hu_rf_norm_project" && __hu_rf_project_in_temp=1
      _HOOK_UTR_TARGET_PHYSICAL=0
      ((__hu_rf_project_in_temp)) || return 1
    fi
  elif command -v git >/dev/null 2>&1; then
    local __hu_rf_file_physical __hu_rf_file_dir
    hook::physical_path_to __hu_rf_file_physical "$__hu_rf_file" || :
    if [[ -L "$__hu_rf_file" && "$__hu_rf_file_physical" == "$__hu_rf_file" ]]; then
      return 1
    fi
    hook::dirname_to __hu_rf_file_dir "$__hu_rf_file_physical"
    if ! hook::in_git_working_tree "$__hu_rf_file_dir"; then
      return 1
    fi
  else
    return 1
  fi
  printf -v "$__hu_rf_dest" '%s' "$__hu_rf_file"
}
