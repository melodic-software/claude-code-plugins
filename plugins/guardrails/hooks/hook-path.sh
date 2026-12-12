# GENERATED from lib/hook-path.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

[[ -n "${_HOOK_UTILS_LOADED:-}" || -n "${_HOOK_PATH_LOADED:-}" ]] && return 0
readonly _HOOK_PATH_LOADED=1

hook::normalize_path_to() {
  local __hu_p="${2//\\//}"
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32)
      if [[ "$__hu_p" =~ ^/([a-zA-Z])/ || "$__hu_p" =~ ^([a-zA-Z]):/ ]]; then
        local __hu_rest="${__hu_p:2}"
        printf -v "$1" '%s' "${BASH_REMATCH[1]^}:${__hu_rest,,}"
        return 0
      fi
      ;;
    *) ;;
  esac
  printf -v "$1" '%s' "$__hu_p"
}

hook::expand_8dot3_to() {
  local __hu_p="$2"
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32) ;;
    *)
      printf -v "$1" '%s' "$__hu_p"
      return 0
      ;;
  esac
  if [[ "$__hu_p" == *~* ]] && command -v cygpath >/dev/null 2>&1; then
    local __hu_plain __hu_long
    if __hu_plain=$(cygpath -m -- "$__hu_p" 2>/dev/null) &&
      __hu_long=$(cygpath -l -m -- "$__hu_p" 2>/dev/null) &&
      [[ -n "$__hu_long" && "$__hu_long" != "$__hu_plain" ]]; then
      printf -v "$1" '%s' "$__hu_long"
      return 0
    fi
  fi
  printf -v "$1" '%s' "$__hu_p"
}

hook::_physical_builtin_to() {
  [[ "${OSTYPE:-}" == linux* ]] || return 1
  local __hu_pb_dest="$1" __hu_pb_p __hu_pb_out
  shift
  for __hu_pb_p in "$@"; do
    [[ "$__hu_pb_p" == /* && "$__hu_pb_p" != *//* && "$__hu_pb_p" != *$'\n'* ]] || return 1
  done
  __hu_pb_out=$(
    for __hu_pb_p in "$@"; do
      if [[ -d "$__hu_pb_p" ]]; then
        builtin cd -P -- "$__hu_pb_p" 2>/dev/null || exit 1
        printf '%s\n' "$PWD"
      else
        [[ -e "$__hu_pb_p" && ! -L "$__hu_pb_p" ]] || exit 1
        __hu_pb_d=${__hu_pb_p%/*} __hu_pb_b=${__hu_pb_p##*/}
        [[ -n "$__hu_pb_b" && "$__hu_pb_b" != . && "$__hu_pb_b" != .. ]] || exit 1
        builtin cd -P -- "${__hu_pb_d:-/}" 2>/dev/null || exit 1
        printf '%s\n' "${PWD%/}/$__hu_pb_b"
      fi
    done
  ) || return 1
  printf -v "$__hu_pb_dest" '%s' "$__hu_pb_out"
}

# shellcheck disable=SC2034  # public contract: advisory callers may read HOOK_PHYSICAL_PATH_UNRESOLVED
hook::physical_path_to() {
  local __hu_r=""
  HOOK_PHYSICAL_PATH_UNRESOLVED=0
  if hook::_physical_builtin_to __hu_r "$2"; then
    hook::expand_8dot3_to "$1" "$__hu_r"
    return 0
  fi
  if __hu_r=$(realpath -- "$2" 2>/dev/null) || __hu_r=$(readlink -f -- "$2" 2>/dev/null); then
    if [[ -n "$__hu_r" ]]; then
      hook::expand_8dot3_to "$1" "$__hu_r"
      return 0
    fi
  fi
  HOOK_PHYSICAL_PATH_UNRESOLVED=1
  printf -v "$1" '%s' "$2"
  return 1
}

# shellcheck disable=SC2034  # public contract: advisory callers may read HOOK_PHYSICAL_PATH_UNRESOLVED
hook::physical_path() {
  local __hu_v __hu_rc=0
  hook::physical_path_to __hu_v "$1" || __hu_rc=$?
  printf '%s' "$__hu_v"
  return "$__hu_rc"
}

# Parallel indexed arrays: associative arrays need bash 4.0, and this cache runs on 3.2:
# https://tiswww.case.edu/php/chet/bash/NEWS
_HOOK_PHYS_KEYS=()
_HOOK_PHYS_VALS=()
_HOOK_PHYS_RCS=()
_HOOK_PHYS_I=-1
_HOOK_PHYS_SET=$'\x1e'

hook::_phys_cache_index() {
  local __hu_i=$((_HOOK_PHYS_I + 1))
  [[ -n "$1" ]] || return 1
  if [[ "${_HOOK_PHYS_KEYS[__hu_i]-}" == "$1" ]]; then
    _HOOK_PHYS_I=$__hu_i
    return 0
  fi
  [[ "$_HOOK_PHYS_SET" == *$'\x1e'"$1"$'\x1e'* ]] || return 1
  for ((__hu_i = 0; __hu_i < ${#_HOOK_PHYS_KEYS[@]}; __hu_i++)); do
    if [[ "${_HOOK_PHYS_KEYS[__hu_i]}" == "$1" ]]; then
      _HOOK_PHYS_I=$__hu_i
      return 0
    fi
  done
  return 1
}

hook::_phys_cache_forget() {
  hook::_phys_cache_index "$1" && _HOOK_PHYS_KEYS[_HOOK_PHYS_I]=""
  return 0
}

# shellcheck disable=SC2034  # public contract: advisory callers may read HOOK_PHYSICAL_PATH_UNRESOLVED
hook::_physical_cached_to() {
  if hook::_phys_cache_index "$2"; then
    printf -v "$1" '%s' "${_HOOK_PHYS_VALS[_HOOK_PHYS_I]}"
    HOOK_PHYSICAL_PATH_UNRESOLVED=${_HOOK_PHYS_RCS[_HOOK_PHYS_I]}
    return "${_HOOK_PHYS_RCS[_HOOK_PHYS_I]}"
  fi
  local __hu_v __hu_rc=0
  hook::physical_path_to __hu_v "$2" || __hu_rc=$?
  if [[ -n "$2" ]]; then
    _HOOK_PHYS_KEYS+=("$2")
    _HOOK_PHYS_VALS+=("$__hu_v")
    _HOOK_PHYS_RCS+=("$__hu_rc")
    _HOOK_PHYS_SET+="$2"$'\x1e'
  fi
  printf -v "$1" '%s' "$__hu_v"
  return "$__hu_rc"
}

hook::_physical_prime() {
  local -a __hu_todo=()
  local __hu_p __hu_out __hu_i __hu_seen="" __hu_v
  for __hu_p in "$@"; do
    [[ -n "$__hu_p" ]] || continue
    [[ "$__hu_p" == *$'\n'* ]] && return 0
    case "$__hu_seen" in
      *"|$__hu_p|"*) continue ;;
      *) ;;
    esac
    __hu_seen="$__hu_seen|$__hu_p|"
    hook::_phys_cache_index "$__hu_p" && continue
    __hu_todo+=("$__hu_p")
  done
  ((${#__hu_todo[@]} > 1)) || return 0
  if ! hook::_physical_builtin_to __hu_out "${__hu_todo[@]}"; then
    command -v realpath >/dev/null 2>&1 || return 0
    # portability-ok: realpath with several operands is GNU and BSD alike; a host whose realpath rejects it fails the exit-status check and falls back per path
    __hu_out=$(realpath -- "${__hu_todo[@]}" 2>/dev/null) || return 0
  fi
  local -a __hu_lines=()
  hook::_split_lines "$__hu_out" "${#__hu_todo[@]}" || return 0
  for ((__hu_i = 0; __hu_i < ${#__hu_todo[@]}; __hu_i++)); do
    hook::expand_8dot3_to __hu_v "${__hu_lines[__hu_i]}"
    _HOOK_PHYS_KEYS+=("${__hu_todo[__hu_i]}")
    _HOOK_PHYS_VALS+=("$__hu_v")
    _HOOK_PHYS_RCS+=(0)
    _HOOK_PHYS_SET+="${__hu_todo[__hu_i]}"$'\x1e'
  done
  return 0
}

_HOOK_TEMP_CANDS=()
_HOOK_TEMP_WIN_KEY=""
_HOOK_TEMP_WIN=()
hook::_temp_root_candidates() {
  local __hu_cand __hu_seen=""
  _HOOK_TEMP_CANDS=()
  for __hu_cand in "${TMPDIR:-}" "${TMP:-}" "${TEMP:-}" /tmp /var/tmp; do
    [[ -n "$__hu_cand" && -d "$__hu_cand" ]] || continue
    case "$__hu_seen" in
      *"|$__hu_cand|"*) continue ;;
      *) ;;
    esac
    __hu_seen="$__hu_seen|$__hu_cand|"
    _HOOK_TEMP_CANDS+=("$__hu_cand")
  done
  [[ "${1:-}" == --no-drive ]] && return 0
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32) ;;
    *) return 0 ;;
  esac
  ((${#_HOOK_TEMP_CANDS[@]})) || return 0
  if [[ "$_HOOK_TEMP_WIN_KEY" != "$__hu_seen" ]]; then
    hook::_temp_win_spellings "${_HOOK_TEMP_CANDS[@]}" || return 0
    _HOOK_TEMP_WIN_KEY=$__hu_seen
  fi
  for __hu_cand in ${_HOOK_TEMP_WIN[@]+"${_HOOK_TEMP_WIN[@]}"}; do
    [[ -n "$__hu_cand" && -d "$__hu_cand" ]] || continue
    case "$__hu_seen" in
      *"|$__hu_cand|"*) continue ;;
      *) ;;
    esac
    __hu_seen="$__hu_seen|$__hu_cand|"
    _HOOK_TEMP_CANDS+=("$__hu_cand")
  done
}

hook::_split_lines() {
  local __hu_glob=0 IFS=$'\n'
  [[ $- == *f* ]] || __hu_glob=1
  set -f
  # shellcheck disable=SC2206 # splitting one-line-per-operand output is the intent
  __hu_lines=($1)
  ((__hu_glob)) && set +f
  ((${#__hu_lines[@]} == $2))
}

hook::_temp_win_spellings() {
  local __hu_out __hu_i
  local -a __hu_lines=() __hu_mixed=() __hu_tilde=()
  command -v cygpath >/dev/null 2>&1 || return 1
  for __hu_out in "$@"; do
    [[ "$__hu_out" == *$'\n'* ]] && return 1
  done
  __hu_out=$(cygpath -m -- "$@" 2>/dev/null) || return 1
  hook::_split_lines "$__hu_out" "$#" || return 1
  __hu_mixed=("${__hu_lines[@]}")
  _HOOK_TEMP_WIN=()
  for __hu_out in "${__hu_mixed[@]}"; do
    if [[ "$__hu_out" == *~* ]]; then __hu_tilde+=("$__hu_out"); fi
  done
  if ((${#__hu_tilde[@]})) &&
    __hu_out=$(cygpath -l -m -- "${__hu_tilde[@]}" 2>/dev/null) &&
    hook::_split_lines "$__hu_out" "${#__hu_tilde[@]}"; then
    for ((__hu_i = 0; __hu_i < ${#__hu_tilde[@]}; __hu_i++)); do
      if [[ "${__hu_lines[__hu_i]}" != "${__hu_tilde[__hu_i]}" ]]; then
        _HOOK_TEMP_WIN+=("${__hu_lines[__hu_i]}")
      fi
    done
  fi
  _HOOK_TEMP_WIN+=("${__hu_mixed[@]}")
}

_HOOK_UTR_TARGET_PHYSICAL=0
hook::under_temp_root() {
  local target="$1" cand norm phys
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32) hook::normalize_path_to target "$target" ;;
    *) ;;
  esac
  hook::_temp_root_candidates
  for cand in ${_HOOK_TEMP_CANDS[@]+"${_HOOK_TEMP_CANDS[@]}"}; do
    if ((_HOOK_UTR_TARGET_PHYSICAL)); then
      hook::normalize_path_to norm "$cand"
      if [[ "$norm" != / ]]; then
        norm="${norm%/}"
        if [[ -n "$norm" && ("$target" == "$norm" || "$target" == "$norm"/*) ]]; then
          return 0
        fi
      fi
    fi
    hook::_physical_cached_to phys "$cand" || :
    hook::normalize_path_to norm "$phys"
    [[ "$norm" == / ]] && return 0
    norm="${norm%/}"
    [[ -n "$norm" ]] || continue
    [[ "$target" == "$norm" || "$target" == "$norm"/* ]] && return 0
  done
  return 1
}

hook::dirname_to() {
  local __hu_d="${2%/*}"
  [[ "$__hu_d" == "$2" ]] && __hu_d=.
  [[ -n "$__hu_d" ]] || __hu_d=/
  printf -v "$1" '%s' "$__hu_d"
}

hook::walk_up_to() {
  local __hu_wu_dest="$1" __hu_wu_dir="$2" __hu_wu_ceiling="$3"
  local __hu_wu_pred="$4" __hu_wu_mode="${5:-first}"
  local __hu_wu_hit="" __hu_wu_parent __hu_wu_rc
  printf -v "$__hu_wu_dest" '%s' ""
  [[ -n "$__hu_wu_dir" && -n "$__hu_wu_ceiling" ]] || return 1
  while :; do
    "$__hu_wu_pred" "$__hu_wu_dir"
    __hu_wu_rc=$?
    if ((__hu_wu_rc == 0)); then
      __hu_wu_hit="$__hu_wu_dir"
      [[ "$__hu_wu_mode" == topmost ]] || break
    elif ((__hu_wu_rc != 1)); then
      break
    fi
    [[ "$__hu_wu_dir" == "$__hu_wu_ceiling" ]] && break
    __hu_wu_parent="${__hu_wu_dir%/*}"
    [[ -n "$__hu_wu_parent" ]] || __hu_wu_parent=/
    [[ "$__hu_wu_parent" == "$__hu_wu_dir" ]] && break
    __hu_wu_dir="$__hu_wu_parent"
  done
  printf -v "$__hu_wu_dest" '%s' "$__hu_wu_hit"
  [[ -n "$__hu_wu_hit" ]]
}

hook::_rstrip_slashes_to() {
  local __hu_rs_p="$2"
  while [[ "$__hu_rs_p" == */ && "$__hu_rs_p" != / ]]; do
    __hu_rs_p="${__hu_rs_p%/}"
  done
  printf -v "$1" '%s' "$__hu_rs_p"
}

hook::_strip_root_to() {
  local __hu_sr_pre="$3/"
  [[ "$2" == "$__hu_sr_pre"* ]] || { (($4)) && [[ "${2,,}" == "${__hu_sr_pre,,}"* ]]; } || return 1
  printf -v "$1" '%s' "${2:${#__hu_sr_pre}}"
}

# shellcheck disable=SC2034  # public contract: callers may read HOOK_REPO_RELATIVE_DEGRADED
hook::repo_relative_path_to() {
  local __hu_rp_dest="$1"
  local __hu_rp_file_n="$2" __hu_rp_root_n="$3" __hu_rp_rel=""
  local __hu_rp_file_c __hu_rp_root_c
  local __hu_rp_fold=0 __hu_rp_file_lm="" __hu_rp_root_lm=""
  HOOK_REPO_RELATIVE_DEGRADED=0
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32)
      __hu_rp_fold=1
      __hu_rp_file_n="${__hu_rp_file_n//\\//}"
      __hu_rp_root_n="${__hu_rp_root_n//\\//}"
      ;;
    *) ;;
  esac
  hook::_rstrip_slashes_to __hu_rp_root_n "$__hu_rp_root_n"
  hook::_rstrip_slashes_to __hu_rp_file_n "$__hu_rp_file_n"
  __hu_rp_file_c=$__hu_rp_file_n
  __hu_rp_root_c=$__hu_rp_root_n
  if [[ -n "$__hu_rp_root_n" ]]; then
    if ((__hu_rp_fold)); then
      __hu_rp_file_lm=$(cygpath -l -m -- "$__hu_rp_file_n" 2>/dev/null) || __hu_rp_file_lm=""
      __hu_rp_root_lm=$(cygpath -l -m -- "$__hu_rp_root_n" 2>/dev/null) || __hu_rp_root_lm=""
      if [[ -n "$__hu_rp_file_lm" && -n "$__hu_rp_root_lm" ]]; then
        hook::_rstrip_slashes_to __hu_rp_file_c "${__hu_rp_file_lm//\\//}"
        hook::_rstrip_slashes_to __hu_rp_root_c "${__hu_rp_root_lm//\\//}"
      fi
    fi
    hook::_strip_root_to __hu_rp_rel "$__hu_rp_file_c" "$__hu_rp_root_c" "$__hu_rp_fold" ||
      hook::_strip_root_to __hu_rp_rel "$__hu_rp_file_n" "$__hu_rp_root_n" "$__hu_rp_fold" ||
      __hu_rp_rel=$__hu_rp_file_c
  else
    __hu_rp_rel=$__hu_rp_file_n
  fi
  case "$__hu_rp_rel" in
    /* | [A-Za-z]:* | \\\\*)
      __hu_rp_rel="${__hu_rp_rel##*/}"
      __hu_rp_rel="${__hu_rp_rel##*\\}"
      HOOK_REPO_RELATIVE_DEGRADED=1
      ;;
    *) ;;
  esac
  printf -v "$__hu_rp_dest" '%s' "$__hu_rp_rel"
  ((HOOK_REPO_RELATIVE_DEGRADED == 0))
}

hook::path_matches() {
  local __hu_pm_path="$1" __hu_pm_norm __hu_pm_glob
  shift
  hook::normalize_path_to __hu_pm_norm "$__hu_pm_path"
  for __hu_pm_glob in "$@"; do
    # shellcheck disable=SC2254  # the glob is the pattern; quoting would match it literally
    case "$__hu_pm_path" in
      $__hu_pm_glob) return 0 ;;
      *) ;;
    esac
    # shellcheck disable=SC2254  # same, on the normalized spelling
    case "$__hu_pm_norm" in
      $__hu_pm_glob) return 0 ;;
      *) ;;
    esac
  done
  return 1
}
