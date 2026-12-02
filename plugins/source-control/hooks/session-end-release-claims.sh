#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_SESSION_END_RELEASE_CLAIMS_ENABLED:-true}" == "true" ]] || exit 0
HOOK_DIR="${BASH_SOURCE[0]%/*}"
[[ "$HOOK_DIR" == "${BASH_SOURCE[0]}" ]] && HOOK_DIR=.
SCRIPTS="$HOOK_DIR/../scripts"

# shellcheck source=hook-utils.sh
source "$HOOK_DIR/hook-utils.sh"
# shellcheck source=../scripts/lib/worktree-facts.sh
source "$SCRIPTS/lib/worktree-facts.sh"
# shellcheck source=../scripts/worktree-root-resolve.sh
source "$SCRIPTS/worktree-root-resolve.sh"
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
worktree_root_collect_all 2>/dev/null
ROOTS=(${WORKTREE_ROOT_ALL[@]+"${WORKTREE_ROOT_ALL[@]}"})
option_root="${CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT:-}"
# shellcheck disable=SC2016  # the unexpanded placeholder is matched literally
[[ "$option_root" == *'${user_config'* ]] && option_root=""
worktree_root_expand_tilde_to option_root "$option_root"
[[ -n "$option_root" ]] && ROOTS+=("$option_root")
data_root="${CLAUDE_PLUGIN_DATA:-}"
# shellcheck disable=SC2016
[[ "$data_root" == *'${CLAUDE_PLUGIN_DATA'* ]] && data_root=""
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
for common in ${COMMONS[@]+"${COMMONS[@]}"}; do
  for locked in "$common"/worktrees/*/locked; do
    [[ -f "$locked" ]] || continue
    reason=""
    IFS= read -r -d '' reason <"$locked"
    worktree_reason_is_ours "$reason" "$SESSION" || continue
    IFS= read -r wt <"${locked%/locked}/gitdir" || continue
    wt="${wt%$'\r'}"
    wt="${wt%/.git}"
    hook::git_untrusted -C "$common" worktree unlock "$wt" >/dev/null 2>&1 ||
      printf 'source-control: could not release session %s claim on %s\n' "$SESSION" "$wt" >&2
  done
done

exit 0
