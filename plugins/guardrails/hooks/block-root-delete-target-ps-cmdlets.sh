# shellcheck shell=bash

[[ -n "${_RDT_MOD_PS_CMDLETS_LOADED:-}" ]] && return 0
_RDT_MOD_PS_CMDLETS_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_ps_cmd_line() {
  local __w __b
  local -a __st=()
  for __w in "$@" '&'; do
    case "$__w" in
      '&' | '&&' | '|' | '||')
        if ((${#__st[@]})); then
          __b="${__st[0],,}"
          __b="${__b##*[\\/]}"
          __b="${__b%.exe}"
          case "$__b" in
            pwsh | powershell) rdt_ps_shell_from "${__st[@]:1}" ;;
            bash | sh | zsh | dash | ksh | mksh | wsl) rdt_ps_bash_from "$__b" "${__st[@]:1}" ;;
            *) rdt_ps_cmd_rd "${__st[@]}" ;;
          esac
        fi
        __st=()
        ;;
      *)
        rdt_cmd_pct_to __w "$__w"
        __st+=("$__w")
        ;;
    esac
  done
  return 0
}

rdt_ps_bash_from() {
  local -a __bw=("$@")
  local __k
  if [[ -n "$RDT_PS_LIT" ]]; then
    for ((__k = 0; __k < ${#__bw[@]}; __k++)); do
      __bw[__k]="${__bw[__k]//"$RDT_PS_LIT"/\$}"
    done
  fi
  hook::shell_c_operand "${__bw[@]}" || return 0
  local rdt_depth=$((rdt_depth + 1))
  ((rdt_depth > MAX_SEGMENT_DEPTH)) && rdt_block "nesting-too-deep-launcher"
  local RDT_PS_BASHC=$RDT_PS_BASHC
  case "$1" in
    bash | sh | dash | mksh) RDT_PS_BASHC=1 ;;
    *) ;;
  esac
  rdt_load_bash_core
  rdt_shell_prog "$HOOK_SHELL_C_OPERAND" 0
}

rdt_ps_cmd_from() {
  local -a __a=("$@")
  local __i=0 __t
  local -a __parts=()
  while ((__i < ${#__a[@]})); do
    __t="${__a[__i],,}"
    case "$__t" in
      /c | /k)
        __i=$((__i + 1))
        ((__i < ${#__a[@]})) || return 0
        if ((__i == ${#__a[@]} - 1)); then
          rdt_ps_cmd_split_to __parts "${__a[__i]}"
          rdt_ps_cmd_line ${__parts[@]+"${__parts[@]}"}
        else
          rdt_ps_cmd_line "${__a[@]:__i}"
        fi
        return 0
        ;;
      /c?* | /k?*)
        rdt_ps_cmd_split_to __parts "${__a[__i]:2}"
        rdt_ps_cmd_line ${__parts[@]+"${__parts[@]}"}
        return 0
        ;;
      *) ;;
    esac
    __i=$((__i + 1))
  done
}

# shellcheck disable=SC2016  # literal `$(` grouping; invoked from rdt_ps_statement
rdt_ps_ri_check() {
  local -a __w=("$@")
  local __i=0 __rec=0 __param __att __vm
  local -a __paths=()
  while ((__i < ${#__w[@]})); do
    local __v="${__w[__i]}"
    if [[ "$__v" == -* && "$__v" != - ]]; then
      rdt_ps_pick_to __param "$__v" confirm credential debug erroraction errorvariable \
        exclude filter force include informationaction informationvariable literalpath \
        outbuffer outvariable pipelinevariable path recurse stream usetransaction verbose \
        warningaction warningvariable whatif
      case "${__v,,}" in
        -rf | -fr | -rf:* | -fr:*) __rec=1 ;;
        *) ;;
      esac
      case "$__param" in
        recurse)
          if [[ "$__v" == *:* ]]; then
            __att="${__v#*:}"
            [[ -n "$RDT_PS_LIT" ]] && __att="${__att//"$RDT_PS_LIT"/\$}"
            __att="${__att,,}"
            __att="${__att#\$}"
            if [[ "$__att" != "false" && "$__att" != "0" ]]; then
              __rec=1
            fi
          else
            __rec=1
          fi
          ;;
        path | literalpath)
          if [[ "$__v" == *:* && "$__v" != *: ]]; then
            __paths+=("${__v#*:}")
          else
            __i=$((__i + 1))
            while ((__i < ${#__w[@]})) && { [[ "${__w[__i]}" != -* ]] || [[ "${__w[__i]}" == - ]]; }; do
              __paths+=("${__w[__i]}")
              __i=$((__i + 1))
            done
            __i=$((__i - 1))
          fi
          ;;
        filter | include | exclude | credential | stream | erroraction | warningaction | \
          informationaction | errorvariable | warningvariable | informationvariable | \
          outvariable | outbuffer | pipelinevariable)
          [[ "$__v" == *:* ]] || __i=$((__i + 1))
          ;;
        *) ;;
      esac
    else
      __vm="$__v"
      [[ -n "$RDT_PS_LIT" ]] && ((! rdt_ps_lit_kept)) && __vm="${__v//"$RDT_PS_LIT"/\$}"
      case "$__vm" in
        /s | /s/q | /q/s | /sq | /qs) ;;
        '('* | '$('*) rdt_block "pipeline-target" "$__vm" ;;
        *) __paths+=("$__v") ;;
      esac
    fi
    __i=$((__i + 1))
  done
  local __p
  for __p in ${__paths[@]+"${__paths[@]}"}; do
    case "${__p,,}" in
      '$_' | '$_.'* | '$psitem' | '$psitem.'*) rdt_ps_lvl_item=1 ;;
      *) ;;
    esac
  done
  if ((${#__paths[@]} == 0 && rdt_ps_piped)); then
    rdt_ps_list_judge "$rdt_ps_feed_in" ${rdt_ps_feed[@]+"${rdt_ps_feed[@]}"} && return 0
    ((__rec)) && rdt_block "pipeline-target"
    return 0
  fi
  ((__rec)) || return 0
  ((${#__paths[@]})) || rdt_block "empty-operand"
  for __p in "${__paths[@]}"; do
    [[ -n "$__p" ]] || rdt_block "empty-operand"
    [[ "$__p" == "(" || "$__p" == "{" ]] && rdt_block "pipeline-target" "$__p"
    rdt_ps_operand "$__p"
  done
}

rdt_ps_take() {
  RDT_PS_ARG="${__w[__i]}"
  while ((__i + 1 < ${#__w[@]})) && [[ "$RDT_PS_ARG" == *, || "$RDT_PS_ARG" == @ || "${__w[__i + 1]}" == ,* ]]; do
    __i=$((__i + 1))
    RDT_PS_ARG+="${__w[__i]}"
  done
}

# shellcheck disable=SC2016  # a literal `$(` grouping
rdt_ps_move_check() {
  local __kind="$1" __i __n __v __e __fp="" __pos=0 __multi=0
  shift
  local -a __w=("$@") __names=() __pv=() __pw=()
  case "$__kind" in
    move) __names=(path literalpath pspath lp destination force filter include exclude passthru credential whatif confirm) ;;
    clear) __names=(path literalpath pspath lp filter include exclude force credential whatif confirm stream) ;;
    *) __names=(path literalpath pspath lp value passthru filter include exclude force credential whatif confirm nonewline encoding asbytestream stream) ;;
  esac
  for ((__i = 0; __i < ${#__w[@]}; __i++)); do
    if [[ "${__w[__i]}" == -?* ]]; then
      __v="${__w[__i]}"
      rdt_ps_pick_to __n "$__v" "${__names[@]}" "${RDT_PS_COMMON[@]}"
      case "$__n" in
        path | literalpath | pspath | lp | destination | value | filter | include | exclude | credential | stream | encoding) ;;
        *) rdt_ps_common_val "$__n" || continue ;;
      esac
      if [[ "$__v" == *:?* ]]; then
        RDT_PS_ARG="${__v#*:}"
      elif ((__i + 1 < ${#__w[@]})); then
        __i=$((__i + 1))
        rdt_ps_take
      else
        continue
      fi
      case "$__n" in
        path) __pv+=("$RDT_PS_ARG") __pw+=(1) ;;
        literalpath | pspath | lp) __pv+=("$RDT_PS_ARG") __pw+=(0) ;;
        *) ;;
      esac
      continue
    fi
    rdt_ps_take
    __pos=$((__pos + 1))
    ((__pos == 1)) && __fp="$RDT_PS_ARG"
  done
  if ((${#__pv[@]} == 0 && __pos > 0)); then
    __pv=("$__fp")
    __pw=(1)
  fi
  if ((${#__pv[@]} == 0)); then
    ((rdt_ps_piped)) || return 0
    rdt_ps_list_judge "$rdt_ps_feed_in" ${rdt_ps_feed[@]+"${rdt_ps_feed[@]}"} && return 0
    [[ "$__kind" == move ]] && rdt_block "pipeline-target"
    return 0
  fi
  local -a __el=()
  for ((__i = 0; __i < ${#__pv[@]}; __i++)); do
    __v="${__pv[__i]}"
    if [[ -z "$__v" ]]; then
      __el+=("")
      continue
    fi
    while [[ -n "$__v" ]]; do
      __e="${__v%%,*}"
      if [[ "$__v" == *,* ]]; then
        __v="${__v#*,}"
      else
        __v=""
      fi
      [[ -n "$__e" ]] || continue
      ((__pw[__i])) && [[ "$__e" == *['*?[']* ]] && __multi=1
      __el+=("$__e")
    done
  done
  ((${#__el[@]} > 1)) && __multi=1
  for __e in ${__el[@]+"${__el[@]}"}; do
    case "${__e,,}" in
      '$_' | '$_.'* | '$psitem' | '$psitem.'*) __multi=2 ;;
      *) ;;
    esac
  done
  [[ "$__kind" == set ]] && ((__multi == 0)) && return 0
  # shellcheck disable=SC2034  # rdt_ps_lvl_item belongs to rdt_ps_walk in ps-walk.sh
  ((__multi == 2)) && rdt_ps_lvl_item=1
  for __e in ${__el[@]+"${__el[@]}"}; do
    if [[ -z "$__e" ]]; then
      rdt_block "empty-operand"
      continue
    fi
    case "$__e" in
      '(' | '{' | '@' | '('* | '$('* | '@('*) rdt_block "pipeline-target" "$__e" ;;
      *) ;;
    esac
    rdt_ps_operand "$__e"
  done
  return 0
}

rdt_ps_common_val() {
  case "$1" in
    erroraction | warningaction | informationaction | progressaction | errorvariable | \
      warningvariable | informationvariable | outvariable | outbuffer | pipelinevariable | \
      ea | wa | infa | proga | ev | wv | iv | ov | ob | pv) return 0 ;;
    *) return 1 ;;
  esac
}

rdt_ps_pick_to() {
  local __pk_dest="$1" __pk_t="${2#-}" __pk_hit="" __pk_hits=0 __pk_n
  __pk_t="${__pk_t%%:*}"
  __pk_t="${__pk_t,,}"
  shift 2
  for __pk_n in "$@"; do
    if [[ "$__pk_n" == "$__pk_t" ]]; then
      printf -v "$__pk_dest" '%s' "$__pk_n"
      return 0
    fi
    if [[ -n "$__pk_t" && "$__pk_n" == "$__pk_t"* ]]; then
      __pk_hit="$__pk_n"
      __pk_hits=$((__pk_hits + 1))
    fi
  done
  ((__pk_hits == 1)) || __pk_hit=""
  printf -v "$__pk_dest" '%s' "$__pk_hit"
}

rdt_ps_list_judge() {
  local __lin="$1"
  shift
  local -a __lw=("$@") __lp=()
  local __i=0 __c __v __e __n="" __pos=0 __gci=0 __join=0 __dest=0
  while ((__i < ${#__lw[@]})) && [[ "${__lw[__i]}" == "&" ]]; do
    __i=$((__i + 1))
  done
  ((__i < ${#__lw[@]})) || return 1
  __c="${__lw[__i],,}"
  __c="${__c##*[\\/]}"
  __c="${__c%.exe}"
  case "$__c" in
    get-childitem | gci | dir | ls) __gci=1 ;;
    get-item | gi) ;;
    *) return 1 ;;
  esac
  for ((__i = __i + 1; __i < ${#__lw[@]}; __i++)); do
    __v="${__lw[__i]}"
    if ((__join == 0)) && [[ "$__v" == -?* ]]; then
      rdt_ps_pick_to __n "$__v" path literalpath lp pspath filter include exclude depth \
        attributes stream credential recurse force name directory file hidden readonly system \
        followsymlink "${RDT_PS_COMMON[@]}"
      case "$__n" in
        path | literalpath | lp | pspath) __dest=1 ;;
        filter | include | exclude | depth | attributes | stream | credential) __dest=0 ;;
        *)
          rdt_ps_common_val "$__n" || continue
          __dest=0
          ;;
      esac
      if [[ "$__v" == *:?* ]]; then
        __v="${__v#*:}"
      elif ((__i + 1 < ${#__lw[@]})); then
        __i=$((__i + 1))
        __v="${__lw[__i]}"
      else
        continue
      fi
    elif ((__join == 0)); then
      __pos=$((__pos + 1))
      __dest=0
      ((__pos == 1 || __gci == 0)) && __dest=1
    fi
    __join=0
    [[ "$__v" == *, || "$__v" == @ || "${__lw[__i + 1]-}" == ,* ]] && __join=1
    ((__dest)) && __lp+=("$__v")
  done
  if ((${#__lp[@]} == 0)); then
    ((__lin)) && return 1
    __lp=(".")
  fi
  for __v in "${__lp[@]}"; do
    if [[ -z "$__v" ]]; then
      rdt_block "empty-operand"
      continue
    fi
    while [[ -n "$__v" ]]; do
      __e="${__v%%,*}"
      if [[ "$__v" == *,* ]]; then
        __v="${__v#*,}"
      else
        __v=""
      fi
      [[ -n "$__e" ]] || continue
      # shellcheck disable=SC2016  # a literal `$(` grouping
      case "$__e" in
        '(' | '{' | '@' | '('* | '$('* | '@('*) rdt_block "pipeline-target" "$__e" ;;
        *) rdt_ps_operand "$__e" ;;
      esac
    done
  done
  return 0
}
