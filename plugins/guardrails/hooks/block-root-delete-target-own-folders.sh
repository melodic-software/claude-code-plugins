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
  if [[ -n "${CLAUDE_CONFIG_DIR:-}" ]]; then
    rdt_resolve_all "$cfg"
    rdt_winmap_all "${RDT_RES[$cfg]}"
    rdt_compared_to cfgc "$cfg"
    [[ -z "${RDT_TREEC:-}" ]] || ! rdt_within "$cfgc" "$RDT_TREEC" || return 1
    local wt cwdc
    # shellcheck disable=SC2154 # false-positive: RDT_PROT_B is set by block-root-delete-target-judge.sh
    for wt in ${RDT_PROT_B[@]+"${RDT_PROT_B[@]}"}; do
      ! rdt_within "$cfgc" "$wt" || return 1
    done
    if [[ -n "${PAYLOAD_CWD:-}" ]] && rdt_is_local_abs "$PAYLOAD_CWD"; then
      cwdc="${PAYLOAD_CWD//\\//}"
      hook::_rstrip_slashes_to cwdc "$cwdc"
      rdt_resolve_all "$cwdc"
      rdt_winmap_all "${RDT_RES[$cwdc]}"
      rdt_compared_to cwdc "$cwdc"
      ! rdt_within "$cfgc" "$cwdc" || return 1
    fi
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

rdt_safe_prior_words() {
  local w
  while (($#)) && [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*\+?= ]]; do
    [[ ! "${1^^}" =~ ^((PATH|IFS|CDPATH|ENV|BASH_ENV|HOME|TMPDIR)|(LD|DYLD|GIT|XDG|CLAUDE)_[A-Z0-9_]*)\+?= ]] || return 1
    shift
  done
  (($#)) || return 0
  case "$1" in
    cd | pushd | popd | mkdir | touch | echo | printf | cat | mktemp | ls | pwd | test | '[' | true | false | ':' | rm | grep | uniq | head | tail) return 0 ;;
    sort)
      shift
      for w in "$@"; do
        case "$w" in
          --) break ;;
          --co*) return 1 ;;
          *) ;;
        esac
      done
      return 0
      ;;
    cp)
      shift
      for w in "$@"; do
        case "$w" in
          --) break ;;
          --force | --interactive | --no-clobber | --update | --verbose | --dereference | --parents | --no-target-directory | --target-directory | --target-directory=*) ;;
          --*) return 1 ;;
          -?*) [[ "$w" =~ ^-[finuvHLTt]+$ ]] || return 1 ;;
          *) ;;
        esac
      done
      return 0
      ;;
    find)
      shift
      for w in "$@"; do
        case "$w" in
          -exec | -execdir | -ok | -okdir | -delete | -fprint | -fprint0 | -fprintf | -fls) return 1 ;;
          *) ;;
        esac
      done
      return 0
      ;;
    git)
      case "${2-}" in
        rev-parse) return 0 ;;
        worktree)
          ((${_rdt_mi_no_git_meta:-0} == 0)) && [[ "${3-}" == add ]] || return 1
          shift 3
          local nc=0
          while (($#)); do
            case "$1" in
              --) break ;;
              --no-checkout | -n) nc=1 ;;
              --detach | -d | --lock | --reason=* | -f | --force | -q | --quiet) ;;
              -b | -B | --reason) (($# > 1)) && shift || return 1 ;;
              -*) return 1 ;;
              *) ;;
            esac
            shift
          done
          ((nc))
          ;;
        *) return 1 ;;
      esac
      ;;
    *) return 1 ;;
  esac
}

rdt_is_del_words() {
  local w
  while (($#)) && [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*\+?= ]]; do
    [[ ! "${1^^}" =~ ^((PATH|IFS|CDPATH|ENV|BASH_ENV|HOME|TMPDIR)|(LD|DYLD|GIT|XDG|CLAUDE)_[A-Z0-9_]*)\+?= ]] || return 1
    shift
  done
  (($#)) || return 1
  case "$1" in
    rm | unlink | shred | truncate | dd | robocopy) return 0 ;;
    find)
      shift
      while (($#)); do
        case "$1" in
          -exec | -execdir | -ok | -okdir)
            shift
            (($#)) && [[ "${1##*/}" =~ ^(rm|rmdir|unlink|shred|truncate)(\.exe)?$ ]] || return 1
            while (($#)); do
              [[ "$1" == ';' ]] && break
              [[ "$1" == '+' && "${w:-}" == '{}' ]] && break
              w="$1"
              shift
            done
            ;;
          *) ;;
        esac
        (($#)) && shift
      done
      return 0
      ;;
    xargs)
      shift
      while (($#)); do
        case "$1" in
          --)
            shift
            break
            ;;
          --arg-file | --delimiter | --max-args | --max-chars | --max-procs | --process-slot-var)
            shift
            (($#)) && shift
            ;;
          -[adEIJLnPRSs] | -[0oprtx]*[adEIJLnPRSs])
            shift
            (($#)) && shift
            ;;
          -*) shift ;;
          *) break ;;
        esac
      done
      (($#)) && [[ "${1##*/}" =~ ^(rm|rmdir|unlink|shred|truncate)(\.exe)?$ ]]
      ;;
    parallel)
      shift
      while (($#)); do
        case "$1" in
          --)
            shift
            break
            ;;
          -j | --jobs | -P | --max-procs | -n | --max-args | -N | -L | --halt | --retries | --timeout | --delay | --memfree | --load | --nice | -d | --delimiter | -a | --arg-file)
            shift
            (($#)) && shift
            ;;
          -*) shift ;;
          *) break ;;
        esac
      done
      (($#)) && [[ "${1##*/}" =~ ^(rm|rmdir|unlink|shred|truncate)(\.exe)?$ ]]
      ;;
    rsync) [[ " $* " != *' --remove-s'* ]] ;;
    *) return 1 ;;
  esac
}

rdt_is_opaque_del_words() {
  local cmd bad_env=0
  local re_del='(rmtree|rmSync|rm_rf|remove_tree|unlink|rmdir|shred|truncate|robocopy|(^|[^A-Za-z0-9_])(rm|rd|del|remove|delete)([^A-Za-z0-9_]|$))'
  ! rdt_is_del_words "$@" && ! rdt_safe_prior_words "$@" && [[ "$*" =~ $re_del ]] || return 1
  while (($#)) && [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*\+?= ]]; do
    [[ "${1^^}" =~ ^((PATH|IFS|CDPATH|ENV|BASH_ENV|HOME|TMPDIR)|(LD|DYLD|GIT|XDG|CLAUDE)_[A-Z0-9_]*)\+?= ]] && bad_env=1
    shift
  done
  ((bad_env == 0)) && (($#)) || return 0
  cmd="${1##*/}"
  cmd="${cmd,,}"
  cmd="${cmd%.exe}"
  case "$cmd" in
    git)
      case "${2-}" in
        commit | tag | notes | add | status | log | diff | show) return 1 ;;
        *) return 0 ;;
      esac
      ;;
    docker)
      case "${2-}" in
        rm | rmi | ps | logs | inspect | stop | kill | images) return 1 ;;
        *) return 0 ;;
      esac
      ;;
    *) return 0 ;;
  esac
}

# shellcheck disable=SC2329 # false-positive: invoked via callback name by hook::bash_parse_segments
rdt_mi_seg() {
  local idx=${#_rdt_mi_safe[@]} w
  local safe=0 del=0
  if rdt_is_opaque_del_words "$@"; then
    _rdt_mi_bad=1
    return 0
  fi
  if rdt_is_del_words "$@"; then
    del=1
    _rdt_mi_last_del=$idx
    for w in "$@" ${HOOK_SEG_REDIR_TARGET[@]+"${HOOK_SEG_REDIR_TARGET[@]}"}; do
      [[ "$w" == *'$('* || "$w" == *'`'* || "$w" == *'<('* || "$w" == *'>('* ]] && _rdt_mi_check_all=1
    done
  fi
  rdt_safe_prior_words "$@" && safe=1
  if ((${HOOK_BPS_PARSES:-1} > 1)); then
    ((safe || del)) || _rdt_mi_bad=1
    return 0
  fi
  _rdt_mi_safe+=("$safe")
  _rdt_mi_del+=("$del")
}

# shellcheck disable=SC2154 # false-positive: COMMAND and HOOK_* are set by block-root-delete-target.sh / hook-bash-parse.sh
rdt_may_move_in() {
  local _rdt_mi_no_git_meta=0
  [[ "${1-}" == '--no-git-meta' ]] && _rdt_mi_no_git_meta=1
  local _rdt_mi_bad=0 _rdt_mi_last_del=-1 _rdt_mi_check_all=0 __mi_i __mi_after_unsafe=0 __mi_has_other=0 __mi_rc=0
  local -a _rdt_mi_safe=() _rdt_mi_del=()
  local -a __mi_wq=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
  local -a __mi_rop=(${HOOK_SEG_REDIR_OP[@]+"${HOOK_SEG_REDIR_OP[@]}"})
  local -a __mi_rfd=(${HOOK_SEG_REDIR_FD[@]+"${HOOK_SEG_REDIR_FD[@]}"})
  local -a __mi_rtg=(${HOOK_SEG_REDIR_TARGET[@]+"${HOOK_SEG_REDIR_TARGET[@]}"})
  local -a __mi_rq=(${HOOK_SEG_REDIR_QUOTED[@]+"${HOOK_SEG_REDIR_QUOTED[@]}"})
  local -a __mi_ro=(${HOOK_SEG_REDIR_OPAQUE[@]+"${HOOK_SEG_REDIR_OPAQUE[@]}"})
  local -a __mi_hb=(${HOOK_HEREDOC_BODIES[@]+"${HOOK_HEREDOC_BODIES[@]}"})
  local __mi_bp="${HOOK_BPS_PARSES:-0}" __mi_bq="${HOOK_BPS_BACKQUOTES:-0}"
  local __hu_bps_in=""
  hook::bash_parse_segments "$COMMAND" rdt_mi_seg || __mi_rc=$?
  HOOK_SEG_WORD_QUOTED=(${__mi_wq[@]+"${__mi_wq[@]}"})
  HOOK_SEG_REDIR_OP=(${__mi_rop[@]+"${__mi_rop[@]}"})
  HOOK_SEG_REDIR_FD=(${__mi_rfd[@]+"${__mi_rfd[@]}"})
  HOOK_SEG_REDIR_TARGET=(${__mi_rtg[@]+"${__mi_rtg[@]}"})
  HOOK_SEG_REDIR_QUOTED=(${__mi_rq[@]+"${__mi_rq[@]}"})
  HOOK_SEG_REDIR_OPAQUE=(${__mi_ro[@]+"${__mi_ro[@]}"})
  HOOK_HEREDOC_BODIES=(${__mi_hb[@]+"${__mi_hb[@]}"})
  HOOK_BPS_PARSES="$__mi_bp"
  HOOK_BPS_BACKQUOTES="$__mi_bq"
  ((__mi_rc == 0 && _rdt_mi_bad == 0 && _rdt_mi_last_del >= 0)) || return 0
  for ((__mi_i = 0; __mi_i < ${#_rdt_mi_safe[@]}; __mi_i++)); do
    if ((__mi_i < _rdt_mi_last_del)); then
      ((_rdt_mi_safe[__mi_i])) || return 0
    elif ((_rdt_mi_check_all && __mi_i != _rdt_mi_last_del)); then
      ((_rdt_mi_safe[__mi_i])) || return 0
    fi
    ((_rdt_mi_safe[__mi_i])) || __mi_after_unsafe=1
    ((_rdt_mi_safe[__mi_i] || _rdt_mi_del[__mi_i])) || __mi_has_other=1
  done
  if ((__mi_after_unsafe)); then
    local again='(^|[^A-Za-z0-9_-])(for|while|until|function|trap|coproc)([[:space:]]|\()|\([[:space:]]*\)'
    local amp="${COMMAND//&&/ }"
    amp="${amp//&>>/ }"
    amp="${amp//&>/ }"
    amp="${amp//>&/ }"
    amp="${amp//<&/ }"
    [[ ! "$COMMAND" =~ $again && "$COMMAND" != *'`'* && "$COMMAND" != *'<('* && "$COMMAND" != *'>('* ]] || return 0
    [[ "$COMMAND" != *'<<'* || "$COMMAND" != *'$('* ]] || return 0
    [[ "$amp" != *'&'* ]] || return 0
    if ((__mi_has_other)); then
      amp="${amp//||/ }"
      [[ "$amp" != *'|'* ]] || return 0
    fi
  fi
  return 1
}

# shellcheck disable=SC2154 # false-positive: RDT_FIND_PATS is set by rdt_find_by_name in block-root-delete-target-deleters.sh
rdt_git_match_to() {
  local __gm_left __gm_rc=0 __gm_p __gm_list __gm_hit __gm_part
  local -a __gm_names=() __gm_parts=() __gm_stores=()
  printf -v "$1" ''
  RDT_GIT_META=0
  [[ -d "$2" ]] || return 1
  for __gm_p in ${RDT_FIND_PATS[@]+"${RDT_FIND_PATS[@]}"}; do
    __gm_names+=(${__gm_names[@]+-o} -name "$__gm_p" -o -iname "$__gm_p")
  done
  ((${#__gm_names[@]})) || return 1
  rdt_remaining_to __gm_left
  rdt_bounded_to __gm_list "$__gm_left" find "$2" \( -ipath '*/.git/*' \( "${__gm_names[@]}" \) -print -quit \) \
    -o \( -iname .git -print \) -o \( -ipath '*/.work/reaped' -print \) || __gm_rc=$?
  ((__gm_rc == 124)) && rdt_block "too-slow"
  [[ -n "$__gm_list" ]] && RDT_GIT_META=1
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
  if ((__gm_rc != 0)); then
    printf -v "$1" '%s' "$2 (unreadable folder)"
    return 0
  fi
  ((${#__gm_stores[@]})) || return 1
  rdt_remaining_to __gm_left
  __gm_rc=0
  rdt_bounded_to __gm_hit "$__gm_left" find "${__gm_stores[@]}" -mindepth 1 \( "${__gm_names[@]}" \) -print -quit || __gm_rc=$?
  ((__gm_rc == 124)) && rdt_block "too-slow"
  if [[ -n "$__gm_hit" ]]; then
    printf -v "$1" '%s' "$__gm_hit"
    return 0
  fi
  if ((__gm_rc != 0)); then
    printf -v "$1" '%s' "${__gm_stores[0]} (unreadable folder)"
    return 0
  fi
  return 1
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
  if ((RDT_GIT_META)) || [[ "/${start,,}/" == */.git/* ]]; then
    rdt_may_move_in --no-git-meta && rdt_block "protected-tree" "$(rdt_named_target "${p%/*}" "" "$shown"), and the command may change paths or git metadata before the delete"
  fi
  rdt_in_roots "$start" 0 0 && return 0
  targets[k]="${targets[k]%/*}"
  tw[k]="${shown%/}"
  rdt_allowed "$start" 0 0 || rdt_block "outside-tree" "$(rdt_named_target "${p%/*}" "" "$shown")"
}
