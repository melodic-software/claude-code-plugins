#!/usr/bin/env bash
# GENERATED from lib/worktree-root-resolve.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.

WORKTREE_ROOT_CURRENT_KEY="worktreeroot.path"

# shellcheck source=worktree-root-legacy.sh
source "${BASH_SOURCE[0]%/*}/worktree-root-legacy.sh"

worktree_root_git() {
  if declare -F _worktree_root_git >/dev/null 2>&1; then
    _worktree_root_git "$@"
  elif declare -F hook::git_untrusted >/dev/null 2>&1; then
    hook::git_untrusted "$@"
  else
    command git "$@"
  fi
}

# Reads config against an absent git directory, so the cwd repository never decides which
# includeIf targets a listing follows: each target is read as its own file instead. The
# directory sits under the filesystem root because Git for Windows rejects a path whose parent
# is missing (such as /dev/null/...), and only a gitdir pattern matching every path can match it.
_worktree_root_git_norepo() {
  worktree_root_git --git-dir=/.worktree-root-no-repository "$@"
}

worktree_root_last_raw() {
  local repo="$1" key="$2" last="" had=0 line
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    last="$line"
    had=1
  done < <(worktree_root_git -C "$repo" config --get-all --type=path "$key" 2>/dev/null)
  ((had)) || return 1
  printf '%s' "$last"
  return 0
}

worktree_root_resolve() {
  local repo="$1" raw=""
  export WORKTREE_ROOT_VALUE=""
  export WORKTREE_ROOT_KEY_USED=""
  [[ -n "$repo" ]] || return 1
  worktree_root_git -C "$repo" rev-parse --git-dir >/dev/null 2>&1 || return 1

  if raw=$(worktree_root_last_raw "$repo" "$WORKTREE_ROOT_CURRENT_KEY") &&
    [[ -n "$raw" ]]; then
    worktree_root_legacy_retire "$repo"
  elif [[ -n "${WORKTREE_ROOT_LEGACY_KEY:-}" ]] &&
    raw=$(worktree_root_last_raw "$repo" "$WORKTREE_ROOT_LEGACY_KEY") &&
    [[ -n "$raw" ]]; then
    worktree_root_legacy_promote "$repo" || true
  else
    return 1
  fi
  WORKTREE_ROOT_VALUE="$raw"
  WORKTREE_ROOT_KEY_USED="$WORKTREE_ROOT_CURRENT_KEY"
  return 0
}

worktree_root_expand_tilde_to() {
  local -n __wr_out="$1"
  local __wr_p="$2"
  # Config values arrive verbatim, so matching the literal unexpanded tilde is the point.
  # shellcheck disable=SC2088
  if [[ "$__wr_p" == "~/"* && -n "${HOME:-}" ]]; then
    __wr_out="${HOME%/}/${__wr_p#\~/}"
  elif [[ "$__wr_p" == "~" && -n "${HOME:-}" ]]; then
    __wr_out="${HOME%/}"
  else
    __wr_out="$__wr_p"
  fi
}

worktree_root_expand_tilde() {
  local r
  worktree_root_expand_tilde_to r "$1"
  printf '%s' "$r"
}

declare -gA _WORKTREE_ROOT_CANON_MEMO=()

worktree_root_canon_to() {
  local -n __wr_out="$1"
  local __wr_p="$2" __wr_r
  if [[ -n "${_WORKTREE_ROOT_CANON_MEMO[$__wr_p]+x}" ]]; then
    __wr_out="${_WORKTREE_ROOT_CANON_MEMO[$__wr_p]}"
    return 0
  fi
  if __wr_r=$(realpath -- "$__wr_p" 2>/dev/null) || __wr_r=$(readlink -f -- "$__wr_p" 2>/dev/null); then
    [[ -n "$__wr_r" ]] || __wr_r="$__wr_p"
  else
    __wr_r="$__wr_p"
  fi
  _WORKTREE_ROOT_CANON_MEMO["$__wr_p"]="$__wr_r"
  __wr_out="$__wr_r"
}

worktree_root_canon() {
  local r
  worktree_root_canon_to r "$1"
  printf '%s' "$r"
}

_worktree_root_canon_prime() {
  local -a __wr_todo=()
  local -A __wr_queued=()
  local __wr_p __wr_out __wr_i=0
  for __wr_p in "$@"; do
    [[ -n "$__wr_p" && -z "${_WORKTREE_ROOT_CANON_MEMO[$__wr_p]+x}" && -z "${__wr_queued[$__wr_p]+x}" ]] || continue
    [[ "$__wr_p" != *$'\n'* ]] || continue
    __wr_queued["$__wr_p"]=1
    __wr_todo+=("$__wr_p")
  done
  ((${#__wr_todo[@]} > 1)) || return 0
  # portability-ok: realpath with several operands is GNU and BSD alike; a host whose realpath rejects it fails the exit-status check and falls back per path
  __wr_out=$(realpath -- "${__wr_todo[@]}" 2>/dev/null) || return 0
  while IFS= read -r __wr_p; do
    ((__wr_i < ${#__wr_todo[@]})) || return 0
    [[ -n "$__wr_p" ]] && _WORKTREE_ROOT_CANON_MEMO["${__wr_todo[$__wr_i]}"]="$__wr_p"
    __wr_i=$((__wr_i + 1))
  done <<<"$__wr_out"
}

_worktree_root_dirname_to() {
  local -n __wr_out="$1"
  local __wr_p="$2"
  while [[ ${#__wr_p} -gt 1 && "$__wr_p" == */ ]]; do __wr_p="${__wr_p%/}"; done
  if [[ "$__wr_p" != */* ]]; then
    __wr_out="."
    return 0
  fi
  __wr_p="${__wr_p%/*}"
  while [[ ${#__wr_p} -gt 1 && "$__wr_p" == */ ]]; do __wr_p="${__wr_p%/}"; done
  __wr_out="${__wr_p:-/}"
}

_worktree_root_include_path_to() {
  local -n __wr_res="$1"
  local __wr_rp __wr_dir
  worktree_root_expand_tilde_to __wr_rp "$2"
  if [[ "$__wr_rp" != /* && ! "$__wr_rp" =~ ^[A-Za-z]:/ && -n "$3" ]]; then
    _worktree_root_dirname_to __wr_dir "$3"
    __wr_rp="$__wr_dir/$__wr_rp"
  fi
  __wr_res="$__wr_rp"
}

declare -gA _WORKTREE_ROOT_KEYVALS=()
declare -gA _WORKTREE_ROOT_LISTED=()

_worktree_root_stash_key() {
  local legacy="${WORKTREE_ROOT_LEGACY_KEY:-}"
  [[ "$2" == "${WORKTREE_ROOT_CURRENT_KEY,,}" || (-n "$legacy" && "$2" == "${legacy,,}") ]] || return 0
  _WORKTREE_ROOT_KEYVALS["$1"$'\x1f'"$2"]="$3"
}

_worktree_root_parse_config_stream() {
  local stream="${1:-}"
  local origin kv key val ofile cond kind i
  local origin_start=${#WORKTREE_ROOT_ORIGINS[@]} inc_start=${#WORKTREE_ROOT_INC_RESOLVED[@]}
  [[ -n "$stream" ]] && _WORKTREE_ROOT_LISTED["$stream"]=1
  while IFS= read -r -d '' origin && IFS= read -r -d '' kv; do
    origin="${origin//$'\r'/}"
    kv="${kv//$'\r'/}"
    if [[ "$kv" == *$'\n'* ]]; then
      key="${kv%%$'\n'*}"
      val="${kv#*$'\n'}"
    else
      key="$kv"
      val=""
    fi
    ofile=""
    [[ "$origin" == file:* ]] && ofile="${origin#file:}"
    [[ -n "$ofile" ]] && WORKTREE_ROOT_ORIGINS+=("$ofile")
    [[ -n "$stream" ]] && _worktree_root_stash_key "$stream" "$key" "$val"
    kind=""
    cond=""
    if [[ "$key" == "include.path" ]]; then
      kind="include"
    elif [[ "$key" == includeif.*.path ]]; then
      kind="includeif"
      cond="${key#includeif.}"
      cond="${cond%.path}"
    else
      continue
    fi
    WORKTREE_ROOT_INC_KINDS+=("$kind")
    WORKTREE_ROOT_INC_CONDS+=("$cond")
    WORKTREE_ROOT_INC_PATHS+=("$val")
    WORKTREE_ROOT_INC_ORIGINS+=("$ofile")
    _worktree_root_include_path_to val "$val" "$ofile"
    WORKTREE_ROOT_INC_RESOLVED+=("$val")
  done
  _worktree_root_canon_prime "${WORKTREE_ROOT_ORIGINS[@]:origin_start}" "${WORKTREE_ROOT_INC_RESOLVED[@]:inc_start}"
  for ((i = origin_start; i < ${#WORKTREE_ROOT_ORIGINS[@]}; i++)); do
    worktree_root_canon_to "WORKTREE_ROOT_ORIGINS[$i]" "${WORKTREE_ROOT_ORIGINS[$i]}"
  done
  for ((i = inc_start; i < ${#WORKTREE_ROOT_INC_RESOLVED[@]}; i++)); do
    worktree_root_canon_to "WORKTREE_ROOT_INC_RESOLVED[$i]" "${WORKTREE_ROOT_INC_RESOLVED[$i]}"
  done
}

worktree_root_collect_includes() {
  local repo="${1:-}"
  WORKTREE_ROOT_INC_KINDS=()
  WORKTREE_ROOT_INC_CONDS=()
  WORKTREE_ROOT_INC_PATHS=()
  WORKTREE_ROOT_INC_ORIGINS=()
  WORKTREE_ROOT_INC_RESOLVED=()
  WORKTREE_ROOT_ORIGINS=()

  if [[ -n "$repo" ]]; then
    _worktree_root_parse_config_stream < <(
      worktree_root_git -C "$repo" config --list --show-origin -z 2>/dev/null
    )
    return 0
  fi

  _WORKTREE_ROOT_KEYVALS=()
  _WORKTREE_ROOT_LISTED=()
  _worktree_root_parse_config_stream global < <(
    _worktree_root_git_norepo config --global --includes --list --show-origin -z 2>/dev/null
  )

  local -A visited=()
  local orig idx=0 f
  for orig in ${WORKTREE_ROOT_ORIGINS[@]+"${WORKTREE_ROOT_ORIGINS[@]}"}; do
    visited["$orig"]=1
  done
  while ((idx < ${#WORKTREE_ROOT_INC_RESOLVED[@]})); do
    f="${WORKTREE_ROOT_INC_RESOLVED[$idx]}"
    idx=$((idx + 1))
    [[ -n "$f" && -f "$f" && -r "$f" ]] || continue
    [[ -z "${visited[$f]+x}" ]] || continue
    visited["$f"]=1
    _worktree_root_parse_config_stream "$f" < <(
      _worktree_root_git_norepo config --file "$f" --includes --list --show-origin -z 2>/dev/null
    )
  done
  return 0
}

_worktree_root_key_last_to() {
  local -n __wr_out="$1"
  local __wr_stream="$2" __wr_key="${3,,}" __wr_line __wr_last="" __wr_had=0
  local -a __wr_scope=(--global)
  [[ "$__wr_stream" == global ]] || __wr_scope=(--file "$__wr_stream")
  if [[ -z "${_WORKTREE_ROOT_LISTED[$__wr_stream]+x}" ]]; then
    _WORKTREE_ROOT_LISTED["$__wr_stream"]=1
    local __wr_origin __wr_kv __wr_v
    while IFS= read -r -d '' __wr_origin && IFS= read -r -d '' __wr_kv; do
      __wr_kv="${__wr_kv//$'\r'/}"
      __wr_v=""
      [[ "$__wr_kv" == *$'\n'* ]] && __wr_v="${__wr_kv#*$'\n'}"
      _worktree_root_stash_key "$__wr_stream" "${__wr_kv%%$'\n'*}" "$__wr_v"
    done < <(_worktree_root_git_norepo config "${__wr_scope[@]}" --includes --list --show-origin -z 2>/dev/null)
  fi
  [[ -n "${_WORKTREE_ROOT_KEYVALS[$__wr_stream$'\x1f'$__wr_key]+x}" ]] || return 1
  __wr_last="${_WORKTREE_ROOT_KEYVALS[$__wr_stream$'\x1f'$__wr_key]}"
  if [[ ! "$__wr_last" =~ ^(/|[A-Za-z]:[/\\]) || "$__wr_last" == *$'\n'* ]]; then
    __wr_last=""
    while IFS= read -r __wr_line || [[ -n "$__wr_line" ]]; do
      __wr_last="${__wr_line%$'\r'}"
      __wr_had=1
    done < <(_worktree_root_git_norepo config "${__wr_scope[@]}" --includes --get-all --type=path "$__wr_key" 2>/dev/null)
    ((__wr_had)) || return 1
  fi
  __wr_out="$__wr_last"
}

worktree_root_collect_all() {
  WORKTREE_ROOT_ALL=()
  _WORKTREE_ROOT_CANON_MEMO=()
  local -A seen=()
  local val f norm dir stream

  _wt_add_root() {
    local p="${1//\\//}"
    [[ -n "$p" ]] || return 0
    while [[ ${#p} -gt 1 && "$p" == */ ]]; do p="${p%/}"; done
    [[ -z "${seen[$p]+x}" ]] || return 0
    seen["$p"]=1
    WORKTREE_ROOT_ALL+=("$p")
  }

  _wt_root_value() {
    val=""
    if ! _worktree_root_key_last_to val "$1" "$WORKTREE_ROOT_CURRENT_KEY" || [[ -z "$val" ]]; then
      if [[ -n "${WORKTREE_ROOT_LEGACY_KEY:-}" ]]; then
        _worktree_root_key_last_to val "$1" "$WORKTREE_ROOT_LEGACY_KEY" || val=""
      fi
    fi
  }

  worktree_root_collect_includes
  _wt_root_value global
  [[ -n "$val" ]] && _wt_add_root "$val"

  local -A inspected=()
  for f in ${WORKTREE_ROOT_INC_RESOLVED[@]+"${WORKTREE_ROOT_INC_RESOLVED[@]}"}; do
    [[ -n "$f" && -f "$f" && -r "$f" ]] || continue
    [[ -z "${inspected[$f]+x}" ]] || continue
    inspected["$f"]=1
    _wt_root_value "$f"
    [[ -n "$val" ]] || continue
    worktree_root_expand_tilde_to norm "$val"
    if [[ "$norm" != /* && ! "$norm" =~ ^[A-Za-z]:/ ]]; then
      _worktree_root_dirname_to dir "$f"
      norm="$dir/$norm"
    fi
    _wt_add_root "$norm"
  done
  return 0
}

worktree_root_list_all() {
  local root
  worktree_root_collect_all
  for root in ${WORKTREE_ROOT_ALL[@]+"${WORKTREE_ROOT_ALL[@]}"}; do
    printf '%s\n' "$root"
  done
  return 0
}

worktree_root_resolve_main() {
  local repo_dir="." repo_dir_set=0 all_mode=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repo-dir)
        [[ $# -ge 2 ]] || {
          printf 'worktree-root-resolve.sh: --repo-dir requires a value\n' >&2
          return 2
        }
        repo_dir="$2"
        repo_dir_set=1
        shift 2
        ;;
      --all)
        all_mode=1
        shift
        ;;
      -h | --help)
        printf '%s\n' "worktree-root-resolve.sh [--repo-dir <dir> | --all]"
        return 0
        ;;
      *)
        printf 'worktree-root-resolve.sh: unknown argument: %s\n' "$1" >&2
        return 2
        ;;
    esac
  done
  if ((all_mode && repo_dir_set)); then
    printf 'worktree-root-resolve.sh: --all and --repo-dir cannot be combined\n' >&2
    return 2
  fi
  if ((all_mode)); then
    worktree_root_list_all
    return 0
  fi
  if worktree_root_resolve "$repo_dir"; then
    printf '%s\n' "$WORKTREE_ROOT_VALUE"
  fi
  return 0
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  worktree_root_resolve_main "$@"
fi
