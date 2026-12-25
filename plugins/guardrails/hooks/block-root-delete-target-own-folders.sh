# shellcheck shell=bash

[[ -n "${_RDT_MOD_OWN_FOLDERS_LOADED:-}" ]] && return 0
_RDT_MOD_OWN_FOLDERS_LOADED=1

rdt_is_local_abs() {
  rdt_is_abs "$1" && ! rdt_is_unc "$1"
}

# shellcheck disable=SC2154 # false-positive: RDT_RES is set by block-root-delete-target-judge-tree.sh
rdt_cache_folder() {
  local t="$1" c x hc xdg first re='^/mnt/[a-z]/users/[^/]+/appdata/local/temp$'
  local -a dirs=(/dev/shm)
  if [[ -n "$RDT_HOME" ]]; then
    xdg="$RDT_HOME/.cache"
    if [[ -n "${XDG_CACHE_HOME:-}" ]]; then
      c="${XDG_CACHE_HOME//\\//}"
      hook::_rstrip_slashes_to c "$c"
      if rdt_is_local_abs "$c"; then
        rdt_resolve_all "$c" "$RDT_HOME"
        rdt_winmap_all "${RDT_RES[$c]}" "${RDT_RES[$RDT_HOME]}"
        rdt_compared_to x "$c"
        rdt_compared_to hc "$RDT_HOME"
        if [[ "$x" == "$hc"/?* && "${x##*/}" == *[Cc][Aa][Cc][Hh][Ee]* ]] &&
          { [[ -z "${RDT_TREEC:-}" ]] || ! rdt_within "$x" "$RDT_TREEC"; }; then
          xdg="$c"
        fi
      fi
    fi
    dirs+=("$xdg" "$RDT_HOME/.npm/_npx" "$RDT_HOME/.npm/_cacache")
  fi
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
  local hc
  [[ -n "$RDT_HOME" ]] || return 1
  rdt_resolve_all "$RDT_HOME"
  rdt_winmap_all "${RDT_RES[$RDT_HOME]}"
  rdt_compared_to hc "$RDT_HOME"
  rdt_within "$hc" "$1"
}

rdt_in_added_dir() {
  local t="$1" cfg="${CLAUDE_CONFIG_DIR:-$RDT_HOME/.claude}" cfgc file d dc list left
  [[ -n "$RDT_HOME" ]] || return 1
  cfg="${cfg//\\//}"
  hook::_rstrip_slashes_to cfg "$cfg"
  rdt_is_local_abs "$cfg" || return 1
  if [[ -n "${CLAUDE_CONFIG_DIR:-}" && -n "${RDT_TREEC:-}" ]]; then
    rdt_resolve_all "$cfg"
    rdt_winmap_all "${RDT_RES[$cfg]}"
    rdt_compared_to cfgc "$cfg"
    ! rdt_within "$cfgc" "$RDT_TREEC" || return 1
  fi
  file="$cfg/settings.json"
  [[ -f "$file" ]] || return 1
  rdt_remaining_to left
  rdt_bounded_to list "$left" jq -r '.permissions.additionalDirectories[]? | strings | select(contains("\n") | not)' "$file" || return 1
  while IFS= read -r d; do
    d="${d%$'\r'}"
    d="${d//\\//}"
    # shellcheck disable=SC2088 # false-positive: the settings file holds a literal tilde
    [[ "$d" != '~/'?* ]] || d="$RDT_HOME/${d#??}"
    rdt_is_local_abs "$d" || continue
    rdt_resolve_all "$d"
    rdt_winmap_all "${RDT_RES[$d]}"
    rdt_compared_to dc "$d"
    { rdt_root_like "$dc" || rdt_holds_home "$dc"; } && continue
    [[ "$t" == "$dc"/?* ]] && return 0
  done <<<"$list"
  return 1
}

rdt_repository_to() {
  local __rr_d __rr_line __rr_gd
  printf -v "$1" ''
  rdt_parent_to __rr_d "$3"
  while [[ -n "$__rr_d" && "$__rr_d" == */* && "$__rr_d" != / && ! "$__rr_d" =~ ^[A-Za-z]:/$ && ! -e "$__rr_d/.git" && ! -L "$__rr_d/.git" ]]; do
    rdt_deadline
    rdt_parent_to __rr_d "$__rr_d"
  done
  [[ -n "$__rr_d" && "$__rr_d" == */* && "$__rr_d" != / && ! "$__rr_d" =~ ^[A-Za-z]:/$ ]] || return 0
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

rdt_safe_prior_seg() {
  local seg="$1" cmd rest m0
  local re_assign='^[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*([[:space:]]+|$)'
  local re_redir='^([0-9]+)?(>>?|<>|<&|>&|&>>?)[[:space:]]*[^[:space:]]+([[:space:]]+|$)'
  while :; do
    seg="${seg#"${seg%%[![:space:]]*}"}"
    seg="${seg%"${seg##*[![:space:]]}"}"
    if [[ "$seg" == '{' || "$seg" == '{'[[:space:]]* ]]; then
      seg="${seg#\{}"
    elif [[ "$seg" == '}' || "$seg" == *[[:space:]]'}' ]]; then
      seg="${seg%\}}"
    else
      break
    fi
  done
  [[ -n "$seg" ]] || return 0
  while [[ "$seg" =~ $re_assign ]]; do
    m0="${BASH_REMATCH[0]}"
    [[ ! "${m0^^}" =~ ^(PATH|IFS|CDPATH|ENV|BASH_ENV|HOME|TMPDIR|LD_|GIT_|XDG_|CLAUDE_) ]] || return 1
    seg="${seg:${#m0}}"
  done
  while [[ "$seg" =~ $re_redir ]]; do
    seg="${seg:${#BASH_REMATCH[0]}}"
  done
  [[ -n "$seg" ]] || return 0
  cmd="${seg%%[[:space:]]*}"
  rest="${seg#"$cmd"}"
  rest="${rest#"${rest%%[![:space:]]*}"}"
  case "$cmd" in
    cd | pushd | popd | mkdir | cp | touch | echo | printf | cat | mktemp | ls | pwd | test | '[' | true | false | ':' | rm) return 0 ;;
    find) [[ " $rest " != *' -exec'* && " $rest " != *' -ok'* ]] ;;
    git) [[ "$rest" =~ ^(worktree[[:space:]]+add|status|diff|log|rev-parse|branch|show|ls-files)([[:space:]]|$) ]] ;;
    *) return 1 ;;
  esac
}

rdt_is_del_seg() {
  local seg="$1" cmd
  local re_assign='^[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*([[:space:]]+|$)'
  local re_redir='^([0-9]+)?(>>?|<>|<&|>&|&>>?)[[:space:]]*[^[:space:]]+([[:space:]]+|$)'
  seg="${seg#"${seg%%[![:space:]]*}"}"
  while [[ "$seg" == '{' || "$seg" == '{'[[:space:]]* ]]; do
    seg="${seg#\{}"
    seg="${seg#"${seg%%[![:space:]]*}"}"
  done
  while [[ "$seg" =~ $re_assign ]]; do
    seg="${seg:${#BASH_REMATCH[0]}}"
  done
  while [[ "$seg" =~ $re_redir ]]; do
    seg="${seg:${#BASH_REMATCH[0]}}"
  done
  cmd="${seg%%[[:space:]]*}"
  case "$cmd" in
    rm | find | unlink | shred | truncate | dd | robocopy | xargs | parallel) return 0 ;;
    rsync) [[ "$seg" != *--remove-s* ]] ;;
    *) return 1 ;;
  esac
}

rdt_is_opaque_del_seg() {
  local seg="$1"
  local re_del='(rmtree|rmSync|rm_rf|remove_tree|unlink|rmdir|shred|truncate|robocopy|(^|[^A-Za-z0-9_])(rm|rd|del|remove|delete)([^A-Za-z0-9_]|$))'
  ! rdt_is_del_seg "$seg" && ! rdt_safe_prior_seg "$seg" && [[ "$seg" =~ $re_del ]]
}

# shellcheck disable=SC2154 # false-positive: COMMAND is set by block-root-delete-target.sh
rdt_may_move_in() {
  local again='(^|[^A-Za-z0-9_-])(for|while|until|function|trap)[[:space:]]|\(\)'
  [[ ! "$COMMAND" =~ $again && "$COMMAND" != *'`'* && "$COMMAND" != *'<('* && "$COMMAND" != *'>('* ]] || return 0
  local s="$COMMAND" len=${#COMMAND} i=0 ch q="" cur="" depth sub
  local -a segs=() substs=() seg_sub_end=()
  while ((i < len)); do
    ch="${s:i:1}"
    if [[ "$q" == "'" ]]; then
      cur+="$ch"
      [[ "$ch" == "'" ]] && q=""
      i=$((i + 1))
      continue
    fi
    if [[ "$ch" == \\ ]]; then
      ((i + 1 < len)) || return 0
      cur+="${s:i:2}"
      i=$((i + 2))
      continue
    fi
    if [[ "$q" == '"' ]]; then
      if [[ "${s:i:2}" == '$(' ]]; then
        i=$((i + 2))
        depth=1
        sub=""
        while ((i < len && depth > 0)); do
          ch="${s:i:1}"
          if [[ "$ch" == '(' ]]; then
            depth=$((depth + 1))
          elif [[ "$ch" == ')' ]]; then
            depth=$((depth - 1))
            ((depth == 0)) && break
          fi
          sub+="$ch"
          i=$((i + 1))
        done
        ((depth == 0)) && [[ "$sub" != *'$('* && "$sub" != *[$';|&\n`']* && "$sub" != *'<('* && "$sub" != *'>('* ]] || return 0
        substs+=("$sub")
        cur+='$(_)'
        i=$((i + 1))
        continue
      fi
      cur+="$ch"
      [[ "$ch" == '"' ]] && q=""
      i=$((i + 1))
      continue
    fi
    case "$ch" in
      "'" | '"')
        q="$ch"
        cur+="$ch"
        i=$((i + 1))
        ;;
      '$')
        if [[ "${s:i:2}" == '$(' ]]; then
          i=$((i + 2))
          depth=1
          sub=""
          while ((i < len && depth > 0)); do
            ch="${s:i:1}"
            if [[ "$ch" == '(' ]]; then
              depth=$((depth + 1))
            elif [[ "$ch" == ')' ]]; then
              depth=$((depth - 1))
              ((depth == 0)) && break
            fi
            sub+="$ch"
            i=$((i + 1))
          done
          ((depth == 0)) && [[ "$sub" != *'$('* && "$sub" != *[$';|&\n`']* && "$sub" != *'<('* && "$sub" != *'>('* ]] || return 0
          substs+=("$sub")
          cur+='$(_)'
          i=$((i + 1))
        else
          cur+="$ch"
          i=$((i + 1))
        fi
        ;;
      ';' | $'\n')
        segs+=("$cur")
        seg_sub_end+=("${#substs[@]}")
        cur=""
        i=$((i + 1))
        ;;
      '|')
        segs+=("$cur")
        seg_sub_end+=("${#substs[@]}")
        cur=""
        [[ "${s:i:2}" == '||' ]] && i=$((i + 2)) || i=$((i + 1))
        ;;
      '&')
        if [[ "${s:i:2}" == '&&' ]]; then
          segs+=("$cur")
          seg_sub_end+=("${#substs[@]}")
          cur=""
          i=$((i + 2))
        elif [[ "${s:i:2}" == '&>' || (i -gt 0 && ("${s:i-1:1}" == '>' || "${s:i-1:1}" == '<')) ]]; then
          cur+="$ch"
          i=$((i + 1))
        else
          segs+=("$cur")
          seg_sub_end+=("${#substs[@]}")
          cur=""
          i=$((i + 1))
        fi
        ;;
      *)
        cur+="$ch"
        i=$((i + 1))
        ;;
    esac
  done
  [[ -z "$q" ]] || return 0
  segs+=("$cur")
  seg_sub_end+=("${#substs[@]}")
  local last_del=-1 k sub_limit
  for ((k = 0; k < ${#segs[@]}; k++)); do
    rdt_is_opaque_del_seg "${segs[k]}" && return 0
    rdt_is_del_seg "${segs[k]}" && last_del=$k
  done
  ((last_del >= 0)) || return 0
  for ((k = 0; k < last_del; k++)); do
    rdt_safe_prior_seg "${segs[k]}" || return 0
  done
  sub_limit="${seg_sub_end[last_del]}"
  for ((k = 0; k < sub_limit; k++)); do
    rdt_safe_prior_seg "${substs[k]}" || return 0
  done
  return 1
}

# shellcheck disable=SC2154 # false-positive: RDT_FIND_PATS is set by rdt_find_by_name in block-root-delete-target-deleters.sh
rdt_git_match_to() {
  local __gm_left __gm_rc=0 __gm_p __gm_list __gm_hit __gm_part
  local -a __gm_names=() __gm_parts=() __gm_stores=()
  printf -v "$1" ''
  [[ -d "$2" ]] || return 1
  for __gm_p in ${RDT_FIND_PATS[@]+"${RDT_FIND_PATS[@]}"}; do
    __gm_names+=(${__gm_names[@]+-o} -name "$__gm_p" -o -iname "$__gm_p")
  done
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
    if [[ "${__gm_hit,,}" == */.git/* ]]; then
      printf -v "$1" '%s' "$__gm_hit"
      return 0
    fi
    __gm_part="${__gm_hit#"$2"/}"
    IFS=/ read -ra __gm_parts <<<"$__gm_part"
    for __gm_part in "${__gm_parts[@]}"; do
      for __gm_p in "${RDT_FIND_PATS[@]}"; do
        # shellcheck disable=SC2053 # false-positive: the pattern of -name is meant to glob
        [[ "$__gm_part" == $__gm_p || "${__gm_part,,}" == ${__gm_p,,} ]] || continue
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
  for t in ${RDT_CLAUDEC[@]+"${RDT_CLAUDEC[@]}"}; do
    if [[ "$start" == "$t" || "$start" == "$t"/* ]] && { [[ -z "${RDT_SPC:-}" ]] || ! rdt_within "$start" "$RDT_SPC"; }; then
      local cl_rest="${start#"$t"}"
      cl_rest="${cl_rest#/}"
      [[ "$cl_rest" == */*/* ]] || rdt_block "protected-tree" "$(rdt_named_target "${p%/*}" "" "$shown"), Claude Code's temp tree, where sessions keep their scratchpads"
    fi
  done
  [[ "/${start,,}" != */.git ]] || rdt_block "protected-tree" "$(rdt_named_target "${p%/*}" "" "$shown"), a .git"
  rdt_protected "$c" "${targets[k]}" 0 "" 0 0 && rdt_block "protected-tree" "$(rdt_named_target "${p%/*}" "" "$shown"), $RDT_PROT"
  rdt_git_match_to held "${targets[k]%/*}" && rdt_block "protected-tree" "$(rdt_named_target "${p%/*}" "" "$shown"), where the name also selects '$held'"
  rdt_in_roots "$start" 0 0 && return 0
  targets[k]="${targets[k]%/*}"
  tw[k]="${shown%/}"
  rdt_allowed "$start" 0 0 || rdt_block "outside-tree" "$(rdt_named_target "${p%/*}" "" "$shown")"
}
