# shellcheck shell=bash

[[ -n "${_RDT_MOD_OWN_FOLDERS_LOADED:-}" ]] && return 0
_RDT_MOD_OWN_FOLDERS_LOADED=1

rdt_is_local_abs() {
  rdt_is_abs "$1" && ! rdt_is_unc "$1"
}

# shellcheck disable=SC2154 # false-positive: RDT_RES is set by block-root-delete-target-judge-tree.sh
rdt_cache_folder() {
  local t="$1" c x first re='^/mnt/[a-z]/users/[^/]+/appdata/local/temp$'
  local -a dirs=(/dev/shm)
  [[ -z "$RDT_HOME" ]] || dirs+=("${XDG_CACHE_HOME:-$RDT_HOME/.cache}" "$RDT_HOME/.npm/_npx" "$RDT_HOME/.npm/_cacache")
  c="${t,,}"
  if [[ "$c" == /mnt/?/users/*/appdata/local/temp/?* ]]; then
    c="${c%%/appdata/local/temp/*}/appdata/local/temp"
    [[ "$c" =~ $re ]] && dirs+=("${t:0:${#c}}")
  fi
  for c in "${dirs[@]}"; do
    rdt_is_local_abs "$c" || continue
    rdt_resolve_all "$c"
    rdt_winmap_all "${RDT_RES[$c]}"
    rdt_compared_to x "$c"
    { rdt_root_like "$x" || rdt_holds_home "$x"; } && continue
    [[ "$t" == "$x"/?* ]] || continue
    first="${t#"$x"/}"
    first="${first%%/*}"
    [[ "${first,,}" == claude* ]] || return 0
  done
  return 1
}

rdt_holds_home() {
  [[ -n "$RDT_HOME" ]] || return 1
  rdt_resolve_all "$RDT_HOME"
  rdt_within "${RDT_RES[$RDT_HOME]}" "$1"
}

rdt_in_added_dir() {
  local t="$1" d file="${CLAUDE_CONFIG_DIR:-$RDT_HOME/.claude}/settings.json" list left
  [[ -n "$RDT_HOME" && -f "$file" ]] || return 1
  rdt_remaining_to left
  rdt_bounded_to list "$left" jq -r '.permissions.additionalDirectories[]? | strings | select(contains("\n") | not)' "$file" || return 1
  while IFS= read -r d; do
    # shellcheck disable=SC2088 # false-positive: the settings file holds a literal tilde
    [[ "$d" != '~/'?* ]] || d="$RDT_HOME/${d#??}"
    d="${d%$'\r'}"
    rdt_is_local_abs "$d" || continue
    rdt_resolve_all "$d"
    d="${RDT_RES[$d]}"
    { rdt_root_like "$d" || rdt_holds_home "$d"; } && continue
    [[ "$t" == "$d"/?* ]] && return 0
  done <<<"$list"
  return 1
}

rdt_repository_to() {
  local __rr_d="${3%/*}" __rr_line __rr_gd
  printf -v "$1" ''
  while [[ -n "$__rr_d" && ! -e "$__rr_d/.git" && ! -L "$__rr_d/.git" ]]; do __rr_d="${__rr_d%/*}"; done
  [[ -n "$__rr_d" ]] || return 0
  printf -v "$1" '%s' "$__rr_d"
  if [[ -d "$__rr_d/.git" && ! -L "$__rr_d/.git" ]]; then
    printf -v "$2" '%s' "$__rr_d/.git"
    return 0
  fi
  rdt_read_line_to __rr_line "$__rr_d/.git" && [[ "$__rr_line" == "gitdir: "?* ]] || return 1
  __rr_gd="${__rr_line#gitdir: }"
  rdt_is_abs "$__rr_gd" || __rr_gd="$__rr_d/$__rr_gd"
  printf -v "$2" '%s' "$__rr_gd"
  rdt_read_line_to __rr_line "$__rr_gd/gitdir" || return 1
  rdt_is_abs "$__rr_line" || __rr_line="$__rr_gd/$__rr_line"
  [[ "$__rr_line" -ef "$__rr_d/.git" ]]
}

# shellcheck disable=SC2154 # false-positive: COMMAND is set by block-root-delete-target.sh
rdt_may_move_in() {
  local operand="$1" rest="$COMMAND" after gap=$'[^;&|\n]*' del='(^|[^A-Za-z0-9_.-])(rm|find|rsync|unlink|rmtree|rmSync|rimraf)([^A-Za-z0-9_-]|$)'
  local move='(^|[^A-Za-z0-9_./-])((/[a-z/]*/)?(mv|ln|mount|sudo|doas)|git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+(stash[[:space:]]+(pop|branch)|mv|worktree[[:space:]]+move))([[:space:]]|$)|--remove-s'
  local again='(^|[^A-Za-z0-9_-])(for|while|until|function|trap)[[:space:]]|\(\)' unread='[$`{]'
  while [[ "$rest" =~ $move ]]; do
    rest="${rest#*"${BASH_REMATCH[0]}"}"
    [[ ! "$COMMAND" =~ $again ]] || return 0
    if [[ "$rest" =~ $del ]]; then
      after="${rest#*"${BASH_REMATCH[0]}"}"
      [[ "$after" == *"$operand"* && "$after" != *'\ '* && "$after" != *$'\\\n'* ]] || return 0
    fi
    [[ ! "$rest" =~ $del$gap$unread && ! "$rest" =~ $del$gap"$operand" ]] || return 0
  done
  return 1
}

# shellcheck disable=SC2154 # false-positive: RDT_FIND_PATS is set by rdt_find_by_name in block-root-delete-target-deleters.sh
rdt_git_match_to() {
  local __gm_left __gm_rc=0 __gm_p __gm_list __gm_hit __gm_part
  local -a __gm_names=() __gm_parts=() __gm_stores=()
  printf -v "$1" ''
  [[ -d "$2" ]] || return 1
  for __gm_p in ${RDT_FIND_PATS[@]+"${RDT_FIND_PATS[@]}"}; do __gm_names+=(${__gm_names[@]+-o} -iname "$__gm_p"); done
  ((${#__gm_names[@]})) || return 1
  rdt_remaining_to __gm_left
  rdt_bounded_to __gm_list "$__gm_left" find "$2" \( -ipath '*/.git/*' \( "${__gm_names[@]}" \) -print -quit \) \
    -o \( -iname .git -print \) -o \( -ipath '*/.work/reaped' -print \) || __gm_rc=$?
  ((__gm_rc == 124)) && rdt_block "too-slow"
  while IFS= read -r __gm_hit; do
    [[ -n "$__gm_hit" ]] || continue
    if [[ "${__gm_hit,,}" == */.work/reaped ]]; then
      ! rdt_reaped_store "$__gm_hit" || __gm_stores+=("$__gm_hit")
      continue
    fi
    __gm_part="${__gm_hit#"$2"/}"
    IFS=/ read -ra __gm_parts <<<"${__gm_part,,}"
    for __gm_part in "${__gm_parts[@]}"; do
      for __gm_p in "${RDT_FIND_PATS[@]}"; do
        # shellcheck disable=SC2053 # false-positive: the pattern of -name is meant to glob
        [[ "$__gm_part" == ${__gm_p,,} ]] || continue
        printf -v "$1" '%s' "$__gm_hit"
        return 0
      done
    done
  done <<<"$__gm_list"
  ((${#__gm_stores[@]})) || return 1
  rdt_remaining_to __gm_left
  __gm_rc=0
  rdt_bounded_to __gm_hit "$__gm_left" find "${__gm_stores[@]}" -mindepth 1 \( "${__gm_names[@]}" \) -print -quit || __gm_rc=$?
  ((__gm_rc == 124)) && rdt_block "too-slow"
  [[ -n "$__gm_hit" ]] || return 1
  printf -v "$1" '%s' "$__gm_hit"
}

# shellcheck disable=SC2154 # false-positive: c, k, p, targets and tw belong to rdt_judge_pending, which calls this
rdt_found_by_name() {
  local start="${c%/*}" shown="${tw[k]%"$RDT_FOUND"}" t held
  [[ -n "$start" ]] || start=/
  ! rdt_is_root "${start,,}" || rdt_block "outside-tree" "$(rdt_named_target "${p%"$RDT_FOUND"}" "" "$shown")"
  for t in ${RDT_PROT_A[@]+"${RDT_PROT_A[@]}"} ${RDT_PROT_B[@]+"${RDT_PROT_B[@]}"} ${RDT_CLAUDEC[@]+"${RDT_CLAUDEC[@]}"}; do
    [[ "$t" != "$start"/?* ]] || rdt_block "protected-tree" "$(rdt_named_target "${p%/*}" "" "$shown"), a directory holding '$t'"
  done
  [[ "/${start,,}" != */.git ]] || rdt_block "protected-tree" "$(rdt_named_target "${p%/*}" "" "$shown"), a .git"
  rdt_protected "$c" "${targets[k]}" 0 "" 0 0 && rdt_block "protected-tree" "$(rdt_named_target "${p%/*}" "" "$shown"), $RDT_PROT"
  rdt_git_match_to held "${targets[k]%/*}" && rdt_block "protected-tree" "$(rdt_named_target "${p%/*}" "" "$shown"), where the name also selects '$held'"
  rdt_in_roots "$start" 0 0 && return 0
  targets[k]="${targets[k]%/*}"
  tw[k]="${shown%/}"
  rdt_allowed "$start" 0 0 || rdt_block "outside-tree" "$(rdt_named_target "${p%/*}" "" "$shown")"
}
