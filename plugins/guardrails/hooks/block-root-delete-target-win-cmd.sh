# shellcheck shell=bash

[[ -n "${_RDT_MOD_WIN_CMD_LOADED:-}" ]] && return 0
_RDT_MOD_WIN_CMD_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_msys_excluded() {
  local e rest="$2;"
  while [[ -n "$rest" ]]; do
    e="${rest%%;*}"
    rest="${rest#*;}"
    [[ "$e" == '*' || (-n "$e" && "$1" == "$e"*) ]] && return 0
  done
  return 1
}

rdt_robocopy_scan() {
  local k w msys="$1" excl="$2" list=0
  shift 2
  RDT_RC_DEST=0 RDT_RC_SRC=0
  RDT_RC_OP=()
  for ((k = 1; k <= $#; k++)); do
    w="${!k}"
    if ((msys)) && [[ "$w" =~ ^/[A-Za-z]$ ]] && ! rdt_msys_excluded "$w" "$excl"; then
      ((list)) || RDT_RC_OP+=("$((k - 1))")
      continue
    fi
    w="${w,,}"
    [[ "$w" == //* ]] && w="${w#/}"
    [[ "$w" == -?* ]] && w="/${w#-}"
    case "${w%%:*}" in
      /mir | /purge) RDT_RC_DEST=1 list=0 ;;
      /move | /mov) RDT_RC_SRC=1 list=0 ;;
      /xf | /xd | /if) list=1 ;;
      /s | /e | /lev | /z | /b | /zb | /j | /efsraw | /copy | /dcopy | /sec | /copyall | /nocopy | \
        /secfix | /timfix | /a+ | /a- | /create | /fat | /256 | /mon | /mot | /rh | /pf | /ipg | /sj | \
        /sl | /mt | /nodcopy | /nooffload | /compress | /sparse | /noclone | /iomaxsize | /iorate | \
        /threshold | /a | /m | /ia | /xa | /xc | /xn | /xo | /xx | /xl | /im | /is | /it | /max | /min | \
        /maxage | /minage | /maxlad | /minlad | /xj | /fft | /dst | /xjd | /xjf | /r | /w | /reg | /tbd | \
        /lfsm | /l | /x | /v | /ts | /fp | /bytes | /ns | /nc | /nfl | /ndl | /np | /eta | /log | /log+ | \
        /unilog | /unilog+ | /tee | /njh | /njs | /unicode | /job | /save | /quit | /nosd | /nodd)
        list=0
        ;;
      *) ((list)) || RDT_RC_OP+=("$((k - 1))") ;;
    esac
  done
  return 0
}

# shellcheck disable=SC2034,SC2154 # false-positive: words and n come from rdt_check_segment; rdt_deleter is read by rdt_segment
rdt_robocopy_check() {
  local k w msys=1 excl='' unknown=0 envw=0
  local -a op=() tg=()
  for ((k = 0; k < $1; k++)); do
    w="${words[k]}"
    case "$w" in
      MSYS_NO_PATHCONV=* | MSYS2_ARG_CONV_EXCL=*)
        [[ "${w#*=}" == *['$`']* ]] && unknown=1
        if [[ "$w" == MSYS_NO_PATHCONV=* ]]; then
          msys=0
        else
          excl="${w#*=}"
        fi
        ;;
      *)
        w="${w##*/}"
        w="${w,,}"
        if [[ "${w%.exe}" == env ]]; then
          envw=1
        elif ((envw)) && [[ "${words[k]}" == -* ]]; then
          unknown=1
        fi
        ;;
    esac
  done
  if ((unknown)); then
    msys=1 excl=''
  fi
  rdt_robocopy_scan "$msys" "$excl" ${words[@]+"${words[@]:$1+1}"}
  ((RDT_RC_DEST || RDT_RC_SRC)) || return 0
  rdt_deleter=1
  for k in ${RDT_RC_OP[@]+"${RDT_RC_OP[@]}"}; do
    op+=("$((k + $1 + 1))")
  done
  ((unknown)) && tg=(${op[@]+"${op[@]}"})
  for k in ${op[@]+"${op[@]}"}; do
    if rdt_may_split "$k"; then
      tg=("${op[@]}")
      break
    fi
  done
  if ((${#tg[@]} == 0)); then
    ((RDT_RC_SRC && ${#op[@]} > 0)) && tg+=("${op[0]}")
    ((RDT_RC_DEST && ${#op[@]} > 1)) && tg+=("${op[1]}")
  fi
  for k in ${tg[@]+"${tg[@]}"}; do
    rdt_delete_operand "${words[k]}" "${HOOK_SEG_WORD_QUOTED[k]:-0}"
  done
  return 0
}

# shellcheck disable=SC2154 # false-positive: words and n come from rdt_check_segment's dynamic scope
rdt_cmd_check() {
  local k o w j s
  local -a cw=() st=() q0=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
  for ((k = $1 + 1; k < n; k++)); do
    o="${words[k]}"
    [[ "$o" =~ ^//[^/] ]] && o="${o:1}"
    case "${o,,}" in
      /c | /k) break ;;
      /c?* | /k?*)
        rdt_ps_cmd_split_to cw "${o:2}"
        break
        ;;
      *) ;;
    esac
  done
  k=$((k + 1))
  if ((${#cw[@]} == 0 && k < n - 1)); then
    s=$k
    for ((j = k; j <= n; j++)); do
      w='&'
      ((j < n)) && w="${words[j]}"
      case "$w" in
        '&' | '&&' | '|' | '||')
          if ((j > s)); then
            HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]:s:j-s}"})
            rdt_check_segment "${words[@]:s:j-s}"
            HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]}"})
            rdt_cmd_rd_bash "$s" "$j"
          fi
          s=$((j + 1))
          ;;
        *) ;;
      esac
    done
    return 0
  fi
  if ((${#cw[@]} == 0 && k == n - 1)); then
    rdt_ps_cmd_split_to cw "${words[k]}"
  elif ((${#cw[@]} && k < n)); then
    for w in "${words[@]:k}"; do
      [[ "$w" =~ ^//[^/]+$ ]] && w="${w:1}"
      cw+=("$w")
    done
  fi
  for w in ${cw[@]+"${cw[@]}"} '&'; do
    case "$w" in
      '&' | '&&' | '|' | '||')
        ((${#st[@]})) && rdt_ps_cmd_rd "${st[@]}"
        st=()
        ;;
      *)
        rdt_cmd_pct_to w "$w"
        st+=("$w")
        ;;
    esac
  done
  return 0
}

rdt_cmd_rd_bash() {
  local j b lw p q sw='^(/[sq?]+)+$' rec=0 dl=0
  local -a pi=()
  rdt_cmd_base_to b "${words[$1]}"
  case "$b" in
    rd | rmdir) ;;
    del | erase)
      sw='^(/[sqpf?]+)+$'
      dl=1
      ;;
    *) return 0 ;;
  esac
  for ((j = $1 + 1; j < $2; j++)); do
    lw="${words[j],,}"
    if [[ "$lw" =~ ^//[^/]+$ || "$lw" =~ $sw ]]; then
      [[ "${lw//\//}" == *s* ]] && rec=1
    else
      pi+=("$j")
    fi
  done
  ((rec)) || return 0
  ((${#pi[@]} || dl)) || rdt_block "empty-operand"
  for j in ${pi[@]+"${pi[@]}"}; do
    rdt_cmd_pct_to p "${words[j]}"
    q=0
    [[ "$p" == "${words[j]}" ]] && q="${q0[j]:-0}"
    rdt_delete_operand "$p" "$q"
  done
  return 0
}

rdt_cmd_pct_to() {
  local __pw="$2" __po="" __pm __re='%([A-Za-z_][A-Za-z0-9_]*)%'
  while [[ "$__pw" =~ $__re ]]; do
    __pm="${BASH_REMATCH[0]}"
    __po+="${__pw%%"$__pm"*}\${${BASH_REMATCH[1]}}"
    __pw="${__pw#*"$__pm"}"
  done
  printf -v "$1" '%s' "$__po$__pw"
}

rdt_ps_cmd_split_to() {
  local -n __cs_out="$1"
  local __s="$2" __n=${#2} __i=0 __w="" __q=0 __in=0 __c
  __cs_out=()
  while ((__i < __n)); do
    __c="${__s:__i:1}"
    if ((__q)); then
      if [[ "$__c" == '"' ]]; then
        __q=0
      else
        __w+="$__c"
      fi
      __in=1
    else
      case "$__c" in
        '"')
          __q=1
          __in=1
          ;;
        [[:space:]])
          if ((__in)); then
            __cs_out+=("$__w")
            __w=""
            __in=0
          fi
          ;;
        *)
          __w+="$__c"
          __in=1
          ;;
      esac
    fi
    __i=$((__i + 1))
  done
  if ((__in)); then
    __cs_out+=("$__w")
  fi
}

rdt_ps_operand() {
  local w="$1" lit="" re_stream
  [[ -z "$RDT_PS_LIT" && "$w" == *'$'* ]] && rdt_block "control-bytes" "$w"
  if [[ -n "$RDT_PS_LIT" && "$w" == *"$RDT_PS_LIT"* ]]; then
    if [[ "$w" != *'$'* ]]; then
      lit="$w"
      re_stream='^(.+):[^:/\\]*:'"$RDT_PS_LIT"'[A-Za-z0-9_]+$'
      if [[ "$lit" =~ $re_stream ]]; then
        lit="${BASH_REMATCH[1]}"
        [[ "$lit" =~ ^[A-Za-z]$ ]] && lit+=":"
      fi
      lit="${lit//"$RDT_PS_LIT"/\$}"
      if ((rdt_ps_lit_kept)); then
        rdt_check_operand "$lit" 4
        return 0
      fi
    fi
    w="${w//"$RDT_PS_LIT"/\$}"
  fi
  [[ -n "$lit" ]] && rdt_check_operand "$lit" 4
  w="${w//\$\{[eE][nN][vV]:/\$\{}"
  w="${w//\$[eE][nN][vV]:/\$}"
  rdt_check_operand "$w" 0
}

rdt_ps_robocopy_check() {
  local -a __w=() __tg=()
  local __p __k
  for __p in "$@"; do
    [[ "$__p" == "--%" ]] || __w+=("$__p")
  done
  rdt_robocopy_scan 0 '' ${__w[@]+"${__w[@]}"}
  ((RDT_RC_DEST || RDT_RC_SRC)) || return 0
  for __k in ${RDT_RC_OP[@]+"${RDT_RC_OP[@]}"}; do
    case "${__w[__k]}" in
      *'$'* | '(' | '{' | '('* | '@('*)
        for __p in "${RDT_RC_OP[@]}"; do
          __tg+=("${__w[__p]}")
        done
        break
        ;;
      *) ;;
    esac
  done
  if ((${#__tg[@]} == 0)); then
    ((RDT_RC_SRC && ${#RDT_RC_OP[@]} > 0)) && __tg+=("${__w[RDT_RC_OP[0]]}")
    ((RDT_RC_DEST && ${#RDT_RC_OP[@]} > 1)) && __tg+=("${__w[RDT_RC_OP[1]]}")
  fi
  for __p in ${__tg[@]+"${__tg[@]}"}; do
    [[ -z "$__p" ]] && rdt_block "empty-operand"
    # shellcheck disable=SC2016  # a literal `$(` grouping
    case "$__p" in
      '(' | '{' | '('* | '$('* | '@('*) rdt_block "pipeline-target" "$__p" ;;
      *) ;;
    esac
    rdt_ps_operand "$__p"
  done
  return 0
}

rdt_cmd_base_to() {
  local __cb="${2##*[\\/]}"
  __cb="${__cb,,}"
  printf -v "$1" '%s' "${__cb%.exe}"
}

rdt_ps_cmd_rd() {
  local -a __cw=("$@")
  ((${#__cw[@]})) || return 0
  local __base __i __rec=0 __del=0
  rdt_cmd_base_to __base "${__cw[0]}"
  case "$__base" in
    rd | rmdir) ;;
    del | erase) __del=1 ;;
    robocopy)
      rdt_ps_robocopy_check "${__cw[@]:1}"
      return 0
      ;;
    *) return 0 ;;
  esac
  local -a __paths=()
  for ((__i = 1; __i < ${#__cw[@]}; __i++)); do
    if ((__del)); then
      case "${__cw[__i]}" in
        /*) [[ "${__cw[__i],,}" =~ (^|/)[^a/]*s ]] && __rec=1 ;;
        *) __paths+=("${__cw[__i]}") ;;
      esac
      continue
    fi
    case "${__cw[__i],,}" in
      /s* | /q/s | /qs) __rec=1 ;;
      /*) ;;
      *) __paths+=("${__cw[__i]}") ;;
    esac
  done
  ((__rec)) || return 0
  ((__del && ${#__paths[@]} == 0)) && return 0
  ((${#__paths[@]})) || rdt_block "empty-operand"
  local __p
  for __p in "${__paths[@]}"; do
    [[ -n "$__p" ]] || rdt_block "empty-operand"
    rdt_ps_operand "$__p"
  done
}

rdt_ps_quote_gap() {
  [[ "$COMMAND" == *'<#'* || "$COMMAND" == *'@"'* || "$COMMAND" == *"@'"* || "$COMMAND" == *[![:ascii:]]* ]] ||
    [[ ("$COMMAND" == *\$\(* || "$COMMAND" == *\$\{*) && "$COMMAND" == *'"'* ]]
}

# shellcheck disable=SC2034 # false-positive: rdt_ps_piped is read by ps-cmdlets.sh and ps-shells.sh
rdt_init_ps_lit() {
  local rdt_b
  rdt_ps_piped=0
  RDT_PS_LIT=""
  for rdt_b in $'\002' $'\003' $'\004' $'\005' $'\006' $'\007' $'\010' $'\013' \
    $'\014' $'\016' $'\017' $'\020' $'\021' $'\022' $'\023' $'\024' $'\025' \
    $'\026' $'\027' $'\030' $'\031' $'\032' $'\033' $'\034' $'\035' $'\036' $'\037'; do
    if [[ "$COMMAND" != *"$rdt_b"* ]]; then
      RDT_PS_LIT="$rdt_b"
      break
    fi
  done
  rdt_ps_lit_kept=1
  hook::_c_locale rdt_ps_quote_gap && rdt_ps_lit_kept=0
}
