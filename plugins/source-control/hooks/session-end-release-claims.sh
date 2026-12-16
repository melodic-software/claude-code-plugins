#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_SESSION_END_RELEASE_CLAIMS_ENABLED:-true}" == "true" ]] || exit 0
WARM_ONLY=0
[[ "${1:-}" == --warm-roots ]] && WARM_ONLY=1
HOOK_DIR="${BASH_SOURCE[0]%/*}"
[[ "$HOOK_DIR" == "${BASH_SOURCE[0]}" ]] && HOOK_DIR=.
SCRIPTS="$HOOK_DIR/../scripts"

# shellcheck source=hook-json.sh
source "$HOOK_DIR/hook-json.sh"
# shellcheck source=hook-git.sh
source "$HOOK_DIR/hook-git.sh"
# shellcheck source=hook-stdin.sh
source "$HOOK_DIR/hook-stdin.sh"
# shellcheck source=../scripts/lib/worktree-facts.sh
source "$SCRIPTS/lib/worktree-facts.sh"
# shellcheck source=../scripts/worktree-root-resolve.sh
source "$SCRIPTS/worktree-root-resolve.sh"
INPUT=""
hook::buffer_stdin_to INPUT || exit 0

# SessionEnd hooks share one 1.5 s budget: https://code.claude.com/docs/en/hooks#sessionend
SESSION=""
[[ "$INPUT" =~ \"session_id\"[[:space:]]*:[[:space:]]*\"([^\"\\]*)\" ]] && SESSION="${BASH_REMATCH[1]}"
[[ "$SESSION" =~ ^[A-Za-z0-9._:-]{1,128}$ ]] || exit 0
HOOK_CWD=""
if [[ "$INPUT" =~ \"cwd\"[[:space:]]*:[[:space:]]*\"(([^\"\\]|\\.)*)\" ]]; then
  if ! hook::json_unescape_to HOOK_CWD "${BASH_REMATCH[1]}"; then
    if command -v jq >/dev/null 2>&1; then
      HOOK_CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null) || HOOK_CWD=""
    else
      HOOK_CWD=""
      printf 'source-control: jq not found, so the session directory (its path has non-ASCII JSON escapes) was not scanned for claims; install jq\n' >&2
    fi
  fi
  HOOK_CWD="${HOOK_CWD//$'\r'/}"
fi

is_absolute() { [[ "$1" == /* || "$1" =~ ^[A-Za-z]:/ ]]; }

declare -A SEEN=()
COMMONS=()
add_common() {
  [[ -z "${SEEN[$1]+x}" ]] || return 0
  SEEN["$1"]=1
  COMMONS+=("$1")
}
join_path() {
  local base="${1%/}" rel="$2"
  if is_absolute "$rel"; then
    joined="${rel%/}"
    return 0
  fi
  while [[ "$rel" == ../* || "$rel" == .. || "$rel" == ./* ]]; do
    [[ "$rel" == ./* ]] || base="${base%/*}"
    rel="${rel#.}"
    rel="${rel#.}"
    rel="${rel#/}"
  done
  rel="${rel%/}"
  joined="$base${rel:+/$rel}"
}
common_dir_of() {
  local d="$1" g line admin rel joined
  [[ "$d" =~ ^[A-Za-z]:\\ ]] && d="${d//\\//}"
  while [[ -n "$d" ]]; do
    g="$d/.git"
    admin=""
    if [[ -f "$d/HEAD" && ((-d "$d/objects" && -d "$d/refs") || -f "$d/commondir") ]]; then
      admin="$d"
    elif [[ -d "$g" ]]; then
      printf -v common '%s' "$g"
      return 0
    elif [[ -f "$g" ]]; then
      IFS= read -r line <"$g" || [[ -n "$line" ]] || return 1
      admin="${line#gitdir: }"
      admin="${admin%$'\r'}"
      [[ "$admin" == "$line" ]] && return 1
      join_path "$d" "$admin"
      admin="$joined"
    fi
    if [[ -n "$admin" ]]; then
      if [[ -f "$admin/commondir" ]]; then
        IFS= read -r rel <"$admin/commondir" || [[ -n "$rel" ]] || return 1
        join_path "$admin" "${rel%$'\r'}"
        admin="$joined"
      fi
      printf -v common '%s' "$admin"
      return 0
    fi
    [[ "$d" == */* && "$d" != / ]] || return 1
    d="${d%/*}"
  done
  return 1
}
if [[ -n "$HOOK_CWD" ]] && common_dir_of "$HOOK_CWD"; then
  add_common "$common"
fi
data_root="${CLAUDE_PLUGIN_DATA:-}"
# shellcheck disable=SC2016
[[ "$data_root" == *'${CLAUDE_PLUGIN_DATA'* ]] && data_root=""

ROOTS_CACHE=""
cache_slug="${PWD//[^A-Za-z0-9._-]/_}"
((${#cache_slug} > 200)) && cache_slug="${cache_slug: -200}"
[[ -n "$data_root" && -d "$data_root" ]] && ROOTS_CACHE="$data_root/session-end-roots.$cache_slug.cache"
ROOTS_CACHE_KEY="v1"$'\t'"${HOME:-}"$'\t'"${GIT_CONFIG_GLOBAL-}"$'\t'"${XDG_CONFIG_HOME-}"$'\t'"$PWD"
ROOTS_CACHE_TTL=86400

roots_cache_load() {
  local line now written="" key="" ended=0 path state
  local -a roots=() lines=()
  [[ -n "$ROOTS_CACHE" && -f "$ROOTS_CACHE" ]] || return 1
  printf -v now '%(%s)T' -1
  mapfile -t lines <"$ROOTS_CACHE"
  for line in ${lines[@]+"${lines[@]}"}; do
    case "$line" in
      K$'\t'*) key="${line#K$'\t'}" ;;
      T$'\t'*) written="${line#T$'\t'}" ;;
      F$'\t'*)
        line="${line#F$'\t'}"
        state="${line%%$'\t'*}"
        path="${line#*$'\t'}"
        if [[ -e "$path" ]]; then
          [[ "$state" == 1 && ! "$path" -nt "$ROOTS_CACHE" ]] || return 1
        else
          [[ "$state" == 0 ]] || return 1
        fi
        ;;
      L$'\t'*)
        line="${line#L$'\t'}"
        path="${line%%$'\t'*}"
        state="${line#*$'\t'}"
        if [[ -e "$path" ]]; then
          [[ -e "$state" && "$path" -ef "$state" ]] || return 1
        else
          [[ ! -e "$state" ]] || return 1
        fi
        ;;
      R$'\t'*) roots+=("${line#R$'\t'}") ;;
      E) ended=1 ;;
      *) return 1 ;;
    esac
  done
  ((ended)) && [[ "$key" == "$ROOTS_CACHE_KEY" && "$written" =~ ^[0-9]+$ ]] || return 1
  ((now >= written && now - written < ROOTS_CACHE_TTL)) || return 1
  ROOTS=(${roots[@]+"${roots[@]}"})
}

roots_cache_store() {
  [[ -n "$ROOTS_CACHE" ]] || return 0
  local now f i raw
  local -A listed=() linked=()
  local -a files=("${GIT_CONFIG_GLOBAL:-${HOME:-}/.gitconfig}" "${XDG_CONFIG_HOME:-${HOME:-}/.config}/git/config"
    ${WORKTREE_ROOT_ORIGINS[@]+"${WORKTREE_ROOT_ORIGINS[@]}"} ${WORKTREE_ROOT_INC_RESOLVED[@]+"${WORKTREE_ROOT_INC_RESOLVED[@]}"})
  local -a raws=("${files[0]}" "${files[1]}")
  for ((i = 0; i < ${#WORKTREE_ROOT_INC_PATHS[@]}; i++)); do
    _worktree_root_include_path_to raw "${WORKTREE_ROOT_INC_PATHS[$i]}" "${WORKTREE_ROOT_INC_ORIGINS[$i]}"
    raws+=("$raw")
  done
  printf -v now '%(%s)T' -1
  {
    printf 'K\t%s\nT\t%s\n' "$ROOTS_CACHE_KEY" "$now"
    for f in "${files[@]}"; do
      [[ -n "$f" && -z "${listed[$f]+x}" && "$f" != *$'\n'* ]] || continue
      listed["$f"]=1
      if [[ -e "$f" ]]; then printf 'F\t1\t%s\n' "$f"; else printf 'F\t0\t%s\n' "$f"; fi
    done
    for raw in "${raws[@]}"; do
      [[ -n "$raw" && -z "${linked[$raw]+x}" && "$raw" != *[$'\n\t']* ]] || continue
      linked["$raw"]=1
      f="${_WORKTREE_ROOT_CANON_MEMO[$raw]:-$raw}"
      [[ "$f" != *[$'\n\t']* ]] && printf 'L\t%s\t%s\n' "$raw" "$f"
    done
    for f in ${ROOTS[@]+"${ROOTS[@]}"}; do
      [[ "$f" != *$'\n'* ]] && printf 'R\t%s\n' "$f"
    done
    printf 'E\n'
  } >"$ROOTS_CACHE.$$.tmp" 2>/dev/null && mv -f -- "$ROOTS_CACHE.$$.tmp" "$ROOTS_CACHE" 2>/dev/null || :
  local -a expired=()
  local tag written
  for f in "${ROOTS_CACHE%/*}"/session-end-roots.*cache*; do
    [[ -f "$f" && "$f" != "$ROOTS_CACHE" ]] || continue
    tag="" written=""
    { read -r _ && read -r tag written; } <"$f" 2>/dev/null
    [[ "$tag" == T && "$written" =~ ^[0-9]+$ ]] && ((now - written < ROOTS_CACHE_TTL)) || expired+=("$f")
  done
  ((${#expired[@]} == 0)) || rm -f -- "${expired[@]}" 2>/dev/null || :
}

((WARM_ONLY)) && [[ -z "$ROOTS_CACHE" ]] && exit 0
if ! roots_cache_load; then
  worktree_root_collect_all 2>/dev/null
  ROOTS=(${WORKTREE_ROOT_ALL[@]+"${WORKTREE_ROOT_ALL[@]}"})
  roots_cache_store
fi
((WARM_ONLY)) && exit 0
option_root="${CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT:-}"
# shellcheck disable=SC2016  # the unexpanded placeholder is matched literally
[[ "$option_root" == *'${user_config'* ]] && option_root=""
worktree_root_expand_tilde_to option_root "$option_root"
[[ -n "$option_root" ]] && ROOTS+=("$option_root")
[[ -n "$data_root" ]] && ROOTS+=("$data_root/worktrees")

for root in ${ROOTS[@]+"${ROOTS[@]}"}; do
  for gitfile in "$root"/*/.git; do
    [[ -f "$gitfile" ]] || continue
    IFS= read -r line <"$gitfile" || continue
    admin="${line#gitdir: }"
    admin="${admin%$'\r'}"
    common="${admin%/worktrees/*}"
    [[ "$common" != "$admin" ]] && is_absolute "$common" && add_common "$common"
  done
done

unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_CEILING_DIRECTORIES GIT_DISCOVERY_ACROSS_FILESYSTEM \
  GIT_INDEX_FILE GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
release_claim() {
  local current="" wt
  worktree_claim_guard_at "$common" || return 1
  [[ -f "$locked" && ! -L "$locked" ]] || return 1
  IFS= read -r -d '' current <"$locked"
  [[ "$current" == "$reason" ]] || return 1
  IFS= read -r wt <"${locked%/locked}/gitdir" || return 1
  wt="${wt%$'\r'}"
  wt="${wt%/.git}"
  hook::git_untrusted -C "$common" worktree unlock "$wt" >/dev/null 2>&1 ||
    printf 'source-control: could not release session %s claim on %s\n' "$SESSION" "$wt" >&2
} 8>&-

for common in ${COMMONS[@]+"${COMMONS[@]}"}; do
  for locked in "$common"/worktrees/*/locked; do
    [[ -f "$locked" ]] || continue
    reason=""
    IFS= read -r -d '' reason <"$locked"
    worktree_reason_is_ours "$reason" "$SESSION" || continue
    release_claim || continue
  done
done

exit 0
