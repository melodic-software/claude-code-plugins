# shellcheck shell=bash

[[ -n "${_RDT_MOD_PATHS_LOADED:-}" ]] && return 0
_RDT_MOD_PATHS_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_squeeze_slashes_to() {
  local __sq_p="${2//\\//}" __sq_lead=""
  if rdt_is_unc "$__sq_p"; then
    __sq_lead=/
    __sq_p="${__sq_p#/}"
  fi
  while [[ "$__sq_p" == *//* ]]; do __sq_p="${__sq_p//\/\//\/}"; done
  printf -v "$1" '%s' "$__sq_lead$__sq_p"
}

rdt_normalize_to() {
  local __rdt_dest="$1" __rdt_s="$2"
  rdt_squeeze_slashes_to __rdt_s "${__rdt_s,,}"
  rdt_strip_nameless_to __rdt_s "$__rdt_s" 0
  printf -v "$__rdt_dest" '%s' "$__rdt_s"
}

rdt_strip_nameless_to() {
  local __sn_s="$2" __sn_min="$3" __sn_i __sn_d=0 __sn_k __sn_cut __sn_end
  local -a __sn_cuts=()
  if [[ "$__sn_s" != *'${'* ]]; then
    while [[ "$__sn_s" == */* ]]; do
      __sn_cut="${__sn_s%/*}"
      if ((${#__sn_cut} < __sn_min)) || [[ "${__sn_s##*/}" == *[[:alnum:]_]* ]]; then break; fi
      __sn_s="$__sn_cut"
    done
    [[ -z "$__sn_s" && "$__sn_min" == 0 ]] && __sn_s="/"
    printf -v "$1" '%s' "$__sn_s"
    return 0
  fi
  for ((__sn_i = 0; __sn_i < ${#__sn_s}; __sn_i++)); do
    case "${__sn_s:__sn_i:1}" in
      '$')
        if [[ "${__sn_s:__sn_i+1:1}" == '{' ]]; then
          __sn_d=$((__sn_d + 1))
          __sn_i=$((__sn_i + 1))
        fi
        ;;
      '}') ((__sn_d > 0)) && __sn_d=$((__sn_d - 1)) ;;
      /) ((__sn_d == 0)) && __sn_cuts+=("$__sn_i") ;;
      *) ;;
    esac
  done
  __sn_end=${#__sn_s}
  for ((__sn_k = ${#__sn_cuts[@]} - 1; __sn_k >= 0; __sn_k--)); do
    __sn_cut=${__sn_cuts[__sn_k]}
    ((__sn_cut >= __sn_min)) || break
    [[ "${__sn_s:__sn_cut+1:__sn_end-__sn_cut-1}" == *[[:alnum:]_]* ]] && break
    __sn_end=$__sn_cut
  done
  __sn_s="${__sn_s:0:__sn_end}"
  [[ -z "$__sn_s" && "$__sn_min" == 0 ]] && __sn_s="/"
  printf -v "$1" '%s' "$__sn_s"
}

rdt_is_root() {
  local s="$1"
  [[ -n "$s" ]] || return 1
  case "$s" in
    '/' | '~' | '$home' | '${home}') return 0 ;;
    *) ;;
  esac
  [[ "$s" =~ ^/+$ ]] && return 0
  [[ "$s" =~ ^//[^/]+/[^/]+$ ]] && return 0
  [[ "$s" =~ ^([a-z]:|/[a-z]|/cygdrive/[a-z]|/mnt/[a-z])$ ]]
}

rdt_strip_tail_to() {
  rdt_strip_nameless_to "$1" "$2" 1
}

rdt_is_unc() {
  [[ "$1" == //* && "$1" != ///* ]]
}

rdt_parent_to() {
  local __rpt_p="${2%/*}"
  [[ -z "$__rpt_p" ]] && __rpt_p=/
  [[ "$__rpt_p" =~ ^[A-Za-z]:$ ]] && __rpt_p="$__rpt_p/"
  printf -v "$1" '%s' "$__rpt_p"
}

rdt_nearest_to() {
  local __rn_a="$3"
  while [[ -n "$__rn_a" && "$__rn_a" == */* && "$__rn_a" != / && ! "$__rn_a" =~ ^[A-Za-z]:/$ ]]; do
    rdt_deadline
    if [[ "$2" == -d ]]; then [[ -d "$__rn_a" ]] && break; else [[ -e "$__rn_a" ]] && break; fi
    rdt_parent_to __rn_a "$__rn_a"
  done
  [[ "$2" == -d && ! -d "$__rn_a" ]] && __rn_a=""
  printf -v "$1" '%s' "$__rn_a"
}

rdt_note_cdpath() {
  [[ "$1" == CDPATH=* ]] && rdt_cdpath=1
  return 0
}

rdt_is_abs() {
  [[ "$1" == /* || "$1" =~ ^[A-Za-z]:/ ]]
}

rdt_lex_to() {
  local __rl_p="$2" __rl_pre="" __rl_c __rl_out=""
  local -a __rl_st=()
  if [[ "$__rl_p" =~ ^([A-Za-z]:)(.*)$ ]]; then
    __rl_pre="${BASH_REMATCH[1]}"
    __rl_p="${BASH_REMATCH[2]}"
  elif rdt_is_unc "$__rl_p"; then
    __rl_pre="/"
  fi
  while :; do
    __rl_c="${__rl_p%%/*}"
    case "$__rl_c" in
      '' | .) ;;
      ..) ((${#__rl_st[@]})) && __rl_st=("${__rl_st[@]:0:${#__rl_st[@]}-1}") ;;
      *) __rl_st+=("$__rl_c") ;;
    esac
    [[ "$__rl_p" == */* ]] || break
    __rl_p="${__rl_p#*/}"
  done
  for __rl_c in ${__rl_st[@]+"${__rl_st[@]}"}; do __rl_out+="/$__rl_c"; done
  printf -v "$1" '%s' "$__rl_pre${__rl_out:-/}"
}

rdt_join_to() {
  if [[ -z "$3" ]]; then
    printf -v "$1" '%s' "$2"
  elif [[ "$2" == */ ]]; then
    printf -v "$1" '%s' "$2${3#/}"
  else
    printf -v "$1" '%s' "$2/${3#/}"
  fi
}

rdt_canon_to() {
  local __rc_p
  rdt_squeeze_slashes_to __rc_p "$2"
  [[ "$__rc_p" == ?*/ && ! "$__rc_p" =~ ^[A-Za-z]:/$ ]] && __rc_p="${__rc_p%/}"
  hook::normalize_path_to __rc_p "$__rc_p"
  ((RDT_WIN)) && __rc_p="${__rc_p,,}"
  printf -v "$1" '%s' "$__rc_p"
}

rdt_root_like() {
  [[ "$1" == / || "$1" =~ ^[A-Za-z]:/?$ || "$1" =~ ^/[A-Za-z]$ ]]
}

# shellcheck disable=SC2034 # false-positive: RDT_PL_* outputs are read by judge.sh
rdt_place_to() {
  local __rp_t="${2//\\//}" __rp_q="$3" __rp_dir="" __rp_last __rp_pre __rp_rest __rp_slash=0
  RDT_PL_ABS=0
  RDT_PL_GLOB=0
  RDT_PL_MODE=leaf
  RDT_PL_ENUM=""
  RDT_PL_FULL=""
  RDT_PL_SLASH=0
  [[ -n "$__rp_t" ]] || return 1
  [[ "$__rp_t" == *$'\n'* ]] && return 2
  [[ "$__rp_t" =~ ^//[?.]/([A-Za-z]:/.*)$ ]] && __rp_t="${BASH_REMATCH[1]}"
  if ((__rp_q < 2 || __rp_q == 4)); then
    # shellcheck disable=SC2088 # false-positive: matching the literal text, expanded by hand below
    case "$__rp_t" in
      '~' | '~/'*)
        [[ -n "$RDT_HOME" ]] || return 1
        __rp_t="$RDT_HOME${__rp_t#\~}"
        ;;
      '~+' | '~+/'*) __rp_t=".${__rp_t#\~+}" ;;
      '~'*) return 2 ;;
      *) ;;
    esac
  fi
  if ((__rp_q < 3)); then
    case "$__rp_t" in
      '$HOME' | '$HOME/'*)
        [[ -n "$RDT_HOME" ]] || return 1
        __rp_t="$RDT_HOME${__rp_t#\$HOME}"
        ;;
      '${HOME}' | '${HOME}/'*)
        [[ -n "$RDT_HOME" ]] || return 1
        __rp_t="$RDT_HOME${__rp_t#\$\{HOME\}}"
        ;;
      *) ;;
    esac
    case "$__rp_t" in
      *'$'* | *'`'*) return 1 ;;
      *) ;;
    esac
  fi
  if rdt_is_abs "$__rp_t"; then
    RDT_PL_ABS=1
  elif [[ "$__rp_t" =~ ^[A-Za-z]: ]]; then
    return 1
  fi
  while [[ "$__rp_t" == ?*/ ]]; do
    __rp_t="${__rp_t%/}"
    __rp_slash=1
  done
  RDT_PL_FULL="$__rp_t"
  RDT_PL_SLASH=$__rp_slash
  if ((__rp_q != 3)) && [[ "$__rp_t" == *[*?[]* ]]; then
    local __rp_c __rp_seen=0 __rp_ifs="$IFS"
    local -a __rp_cs=()
    IFS=/ read -r -a __rp_cs <<<"$__rp_t"
    IFS="$__rp_ifs"
    for __rp_c in ${__rp_cs[@]+"${__rp_cs[@]}"}; do
      [[ "$__rp_c" == *[*?[]* ]] && __rp_seen=1
      ((__rp_seen)) && [[ "$__rp_c" == .. ]] && return 2
    done
    RDT_PL_GLOB=1
    __rp_pre="${__rp_t%%[*?[]*}"
    [[ "$__rp_pre" == */* ]] && __rp_dir="${__rp_pre%/*}"
    __rp_rest="${__rp_t:${#__rp_dir}}"
    __rp_rest="${__rp_rest#/}"
    if [[ -z "$__rp_dir" ]]; then
      if ((RDT_PL_ABS)); then __rp_dir=/; else __rp_dir=.; fi
    fi
    [[ "$__rp_dir" =~ ^[A-Za-z]:$ ]] && __rp_dir="$__rp_dir/"
    if [[ "$__rp_rest" == */* ]]; then
      RDT_PL_MODE=deep
    else
      RDT_PL_MODE=whole
      ((__rp_slash)) && RDT_PL_ENUM="$__rp_rest"
    fi
    __rp_t="$__rp_dir"
  else
    __rp_last="${__rp_t##*/}"
    if ((__rp_slash)) || [[ "$__rp_last" == . || "$__rp_last" == .. ]]; then
      RDT_PL_MODE=whole
    fi
  fi
  printf -v "$1" '%s' "$__rp_t"
}

# shellcheck disable=SC2034 # false-positive: rdt_cd_refuse is read by bash-segment.sh and operands.sh
rdt_refuse_cd() {
  rdt_cd_refuse=1
  rdt_set_add RDT_HERE '!'
  rdt_set_add RDT_NAMED '!'
}

# shellcheck disable=SC2034 # false-positive: RDT_ORIGIN_OVERFLOW is read by rdt_judge_pending in judge.sh
rdt_add_origin() {
  local t o c k rc=0 q="$2" here="" kept=""
  local -a add=() bases=() from=()
  RDT_CD_TO=""
  if [[ "$1" == *'{'* ]] && ((q != 2)); then
    rdt_cd_unknown=1
    return 0
  fi
  if ((q == 2)) && [[ "$1" != *'$'* && "$1" != *'`'* ]]; then q=3; fi
  rdt_place_to t "$1" "$q" || rc=$?
  if ((rc == 2)); then
    rdt_refuse_cd
    return 0
  fi
  if ((rc != 0)); then
    rdt_cd_unknown=1
    return 0
  fi
  if ((RDT_PL_ABS == 0)); then
    rdt_here_to here "$RDT_HERE"
    if [[ " $here " == *' any '* ]]; then
      from=(${RDT_ORIGINS[@]+"${RDT_ORIGINS[@]}"})
    else
      for k in $here; do [[ "$k" == '!' ]] || from+=("${RDT_ORIGINS[k]}"); done
    fi
    for k in $RDT_HERE; do [[ "$k" == [0-9]* ]] || kept+=" $k"; done
  fi
  if ((RDT_PL_GLOB)); then
    local full="$RDT_PL_FULL"
    if ((RDT_PL_ABS)); then bases=(""); else bases=(${from[@]+"${from[@]}"}); fi
    for o in ${bases[@]+"${bases[@]}"}; do
      rdt_glob_dirs "$o" "$full"
      if ((${#RDT_GLOB[@]} != 1)); then
        rdt_refuse_cd
        return 0
      fi
      rdt_lex_to c "${RDT_GLOB[0]}"
      add+=("$c")
    done
  elif ((RDT_PL_ABS)); then
    rdt_lex_to c "$t"
    add=("$c")
  else
    for o in ${from[@]+"${from[@]}"}; do
      rdt_lex_to c "$o/$t"
      add+=("$c")
    done
  fi
  for c in ${add[@]+"${add[@]}"}; do
    for ((k = 0; k < ${#RDT_ORIGINS[@]}; k++)); do
      [[ "${RDT_ORIGINS[k]}" == "$c" ]] && break
    done
    if ((k == ${#RDT_ORIGINS[@]})); then
      if ((k >= MAX_ORIGINS)); then
        RDT_ORIGIN_OVERFLOW=1
        return 0
      fi
      RDT_ORIGINS+=("$c")
    fi
    rdt_set_add RDT_CD_TO "$k"
  done
  rdt_set_add RDT_NAMED "$RDT_CD_TO"
  rdt_set_add RDT_HERE "$RDT_CD_TO"
  rdt_set_add RDT_CD_TO "$kept"
}

# shellcheck disable=SC2034,SC2154 # false-positive: RDT_CD_SURE is read by flow.sh; words, rdt_depth and rdt_fl_depth belong to the scanner that calls this
rdt_note_cd() {
  local verb="$1" off="$2"
  shift 2
  local -a a=("$@")
  local n=$# k=0 w
  if [[ "$verb" == popd ]]; then
    rdt_cd_unknown=1
    return 0
  fi
  while ((k < n)); do
    w="${a[k]}"
    if [[ "$w" == -- ]]; then
      k=$((k + 1))
      break
    fi
    [[ "$w" == -?* && ! "$w" =~ ^-[0-9]+$ ]] || break
    k=$((k + 1))
  done
  if ((k >= n)); then
    if [[ "$verb" == cd ]]; then
      rdt_add_origin '~' 0
    else
      rdt_cd_unknown=1
    fi
    return 0
  fi
  w="${a[k]}"
  case "$w" in
    - | [+-][0-9]*)
      rdt_cd_unknown=1
      return 0
      ;;
    *) ;;
  esac
  if ((rdt_cdpath)); then
    # shellcheck disable=SC2088 # false-positive: matching the literal text of the operand
    case "${w//\\//}" in
      / | /* | [A-Za-z]:/* | . | .. | ./* | ../* | '~' | '~/'*) ;;
      *)
        rdt_refuse_cd
        return 0
        ;;
    esac
  fi
  rdt_add_origin "$w" "${HOOK_SEG_WORD_QUOTED[off + k]:-0}"
  local first_word=0 no_option=0 one_folder=$((k + 1 == n)) own_shell=$((rdt_depth == rdt_fl_depth + 1))
  [[ "$off:${words[0]}" != "1:$verb" ]] || first_word=1
  [[ "$k" != 0 && "$k:${a[0]}" != 1:-- ]] || no_option=1
  if ((first_word && no_option && one_folder && own_shell)) && [[ -n "$RDT_CD_TO" ]]; then RDT_CD_SURE=1; fi
  return 0
}

rdt_note_login() {
  local w
  for w in "$@"; do
    [[ "$w" == -- ]] && break
    if [[ "$w" == - || ("$w" == --l* && "login" == "${w#--}"*) ]] ||
      [[ "$w" =~ ^-[A-Za-z]+$ && "$w" == *l* ]]; then
      rdt_cd_unknown=1
      return 0
    fi
  done
}

# shellcheck disable=SC2034 # false-positive: rdt_cd_unknown is read by bash-segment.sh and operands.sh
rdt_note_launcher_dir() {
  case "$1" in
    env)
      case "$2" in
        -C | --c | --ch | --chd | --chdi | --chdir) (($3)) && rdt_add_origin "$4" "$6" ;;
        --c=* | --ch=* | --chd=* | --chdi=* | --chdir=*) rdt_add_origin "${2#*=}" "$5" ;;
        -C?*) rdt_add_origin "${2#-C}" "$5" ;;
        *) ;;
      esac
      ;;
    sudo)
      case "$2" in
        -D | --chdir) (($3)) && rdt_add_origin "$4" "$6" ;;
        --chdir=*) rdt_add_origin "${2#*=}" "$5" ;;
        -D?*) rdt_add_origin "${2#-D}" "$5" ;;
        --login) rdt_cd_unknown=1 ;;
        *) [[ "$2" =~ ^-[A-Za-z]+$ && "$2" == *i* ]] && rdt_cd_unknown=1 ;;
      esac
      ;;
    *) ;;
  esac
  return 0
}

# shellcheck disable=SC2206 # false-positive: the component is meant to glob; IFS is empty so it cannot split
rdt_glob_dirs() {
  local pat="$2" c d m total=0 IFS=
  local -a cur=() next=() comps=() hits=()
  RDT_GLOB=()
  if [[ -n "$1" ]]; then
    cur=("${1%/}")
  elif [[ "$pat" =~ ^([A-Za-z]:)/(.*)$ ]]; then
    cur=("${BASH_REMATCH[1]}")
    pat="${BASH_REMATCH[2]}"
  else
    cur=("")
  fi
  IFS=/ read -r -a comps <<<"$pat"
  IFS=
  rdt_glob_on
  for c in ${comps[@]+"${comps[@]}"}; do
    [[ -n "$c" ]] || continue
    next=()
    for d in ${cur[@]+"${cur[@]}"}; do
      rdt_deadline
      if [[ "$c" == *[*?[]* ]]; then
        hits=("$d"/$c)
        total=$((total + ${#hits[@]}))
        ((total > MAX_GLOB)) && rdt_block "too-many-glob-entries"
        for m in ${hits[@]+"${hits[@]}"}; do
          [[ -d "$m" ]] && next+=("$m")
        done
      elif [[ -d "$d/$c" ]]; then
        next+=("$d/$c")
      fi
    done
    cur=(${next[@]+"${next[@]}"})
    ((${#cur[@]})) || break
  done
  rdt_glob_off
  RDT_GLOB=(${cur[@]+"${cur[@]}"})
  return 0
}
