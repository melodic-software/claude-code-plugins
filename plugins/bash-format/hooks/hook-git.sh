# GENERATED from lib/hook-git.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

[[ -n "${_HOOK_UTILS_LOADED:-}" || -n "${_HOOK_GIT_LOADED:-}" ]] && return 0
readonly _HOOK_GIT_LOADED=1

hook::in_git_working_tree() {
  (
    unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_CEILING_DIRECTORIES \
      GIT_DISCOVERY_ACROSS_FILESYSTEM
    git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null -C "$1" rev-parse --show-toplevel
  ) >/dev/null 2>&1
}

HOOK_GIT_UNTRUSTED_CONFIG=(core.fsmonitor=false core.hooksPath=/dev/null)
_HOOK_GIT_UNTRUSTED_ARGS=(--no-pager)
for __hu_kv in "${HOOK_GIT_UNTRUSTED_CONFIG[@]}"; do _HOOK_GIT_UNTRUSTED_ARGS+=(-c "$__hu_kv"); done
unset __hu_kv
# git -c overrides the repository's config files, so these keys stay off whatever it sets:
# https://git-scm.com/docs/git#Documentation/git.txt--cltnamegtltvaluegt
hook::git_untrusted() {
  git "${_HOOK_GIT_UNTRUSTED_ARGS[@]}" "$@"
}

hook::git_untrusted_exec() {
  exec git "${_HOOK_GIT_UNTRUSTED_ARGS[@]}" "$@"
}

hook::git_untrusted_env() {
  local n="${GIT_CONFIG_COUNT:-0}" kv
  if [[ ! "$n" =~ ^[0-9]+$ ]]; then
    printf '%s: cannot run the end-of-turn check: GIT_CONFIG_COUNT is not a number\n' "${0##*/}" >&2
    return 1
  fi
  n=$((10#$n))
  for kv in "${HOOK_GIT_UNTRUSTED_CONFIG[@]}"; do
    export "GIT_CONFIG_KEY_$n=${kv%%=*}" "GIT_CONFIG_VALUE_$n=${kv#*=}"
    n=$((n + 1))
  done
  export GIT_CONFIG_COUNT="$n"
}

hook::file_is_gitignored() {
  local file="$1" dir base
  dir="${file%/*}" base="${file##*/}"
  command -v git >/dev/null 2>&1 || return 1
  [[ -n "$base" && "$dir" != "$file" ]] || return 1
  (
    unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_CEILING_DIRECTORIES \
      GIT_DISCOVERY_ACROSS_FILESYSTEM
    cd "${dir:-/}" 2>/dev/null || exit 1
    hook::git_untrusted check-ignore -q -- "./$base" 2>/dev/null
  )
}

hook::gitignored_out_of_scope() {
  [[ "$1" == "true" ]] && return 1
  hook::file_is_gitignored "$2"
}

hook::repo_root_to() {
  hook::repo_root_uncached_to "$@"
}

# shellcheck disable=SC2034 # false-positive: public contract: advisory callers may read HOOK_REPO_ROOT_UNRESOLVED
hook::repo_root_uncached_to() {
  local __hu_rr_dest="$1"
  local __hu_rr_hint="${2:-.}"
  local __hu_rr_val
  HOOK_REPO_ROOT_UNRESOLVED=0
  __hu_rr_val=$(hook::git_untrusted -C "$__hu_rr_hint" rev-parse --show-toplevel 2>/dev/null) || __hu_rr_val=""
  __hu_rr_val="${__hu_rr_val//$'\r'/}"
  if [[ -n "$__hu_rr_val" ]]; then
    printf -v "$__hu_rr_dest" '%s' "$__hu_rr_val"
    return 0
  fi
  __hu_rr_val="${__hu_rr_hint%/.claude}"
  __hu_rr_val="${__hu_rr_val%\\.claude}"
  HOOK_REPO_ROOT_UNRESOLVED=1
  printf -v "$__hu_rr_dest" '%s' "$__hu_rr_val"
  return 1
}

hook::repo_root() {
  local __hu_rr
  hook::repo_root_to __hu_rr "${1:-.}"
  local __hu_rr_st=$?
  printf '%s' "$__hu_rr"
  return "$__hu_rr_st"
}
