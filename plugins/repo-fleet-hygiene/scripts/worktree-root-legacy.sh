# GENERATED from lib/worktree-root-legacy.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

WORKTREE_ROOT_LEGACY_KEY="melodic.worktreeroot"
: "${WORKTREE_ROOT_CURRENT_KEY:=worktreeroot.path}"

worktree_root_legacy_read_only() {
  declare -F _worktree_root_git >/dev/null 2>&1
}

worktree_root_legacy_pairs() {
  local repo="$1" line origin val
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    origin="${line%%$'\t'*}"
    if [[ "$origin" == "$line" ]]; then
      val=""
    else
      val="${line#*$'\t'}"
    fi
    if [[ "$origin" == file:* ]]; then
      origin="${origin#file:}"
    else
      origin=""
    fi
    printf '%s\t%s\n' "$origin" "$val"
  done < <(worktree_root_git -C "$repo" config --show-origin --get-all --type=path \
    "$WORKTREE_ROOT_LEGACY_KEY" 2>/dev/null)
}

_worktree_root_legacy_config() {
  local repo="$1" origin="$2"
  shift 2
  [[ -z "$origin" ]] || set -- --file "$origin" "$@"
  worktree_root_git -C "$repo" config "$@"
}

worktree_root_legacy_write_current() {
  local repo="$1" origin="$2" value="$3"
  _worktree_root_legacy_config "$repo" "$origin" "$WORKTREE_ROOT_CURRENT_KEY" "$value"
}

worktree_root_legacy_unset_file() {
  local repo="$1" origin="$2"
  _worktree_root_legacy_config "$repo" "$origin" --unset-all \
    "$WORKTREE_ROOT_LEGACY_KEY" 2>/dev/null || true
}

worktree_root_legacy_promote() {
  local repo="$1" line origin win_origin="" win_val=""
  local -a origins=()
  worktree_root_legacy_read_only && return 0
  [[ -n "$WORKTREE_ROOT_LEGACY_KEY" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    origin="${line%%$'\t'*}"
    origins+=("$origin")
    win_origin="$origin"
    win_val="${line#*$'\t'}"
  done < <(worktree_root_legacy_pairs "$repo")
  [[ -n "$win_val" ]] || return 0
  worktree_root_legacy_write_current "$repo" "$win_origin" "$win_val" || return 1
  for origin in "${origins[@]}"; do
    worktree_root_legacy_unset_file "$repo" "$origin"
  done
}

worktree_root_legacy_retire() {
  local repo="$1" line origin
  worktree_root_legacy_read_only && return 0
  [[ "${WORKTREE_ROOT_SKIP_RETIRE:-}" == "1" ]] && return 0
  [[ -n "$WORKTREE_ROOT_LEGACY_KEY" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    origin="${line%%$'\t'*}"
    worktree_root_legacy_unset_file "$repo" "$origin"
  done < <(worktree_root_legacy_pairs "$repo")
  return 0
}
