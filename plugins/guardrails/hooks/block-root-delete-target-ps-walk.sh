# shellcheck shell=bash

[[ -n "${_RDT_MOD_PS_WALK_LOADED:-}" ]] && return 0
_RDT_MOD_PS_WALK_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_ps_walk() {
  local __s="$1" __n=${#1} __i=0
  local -a __words=() __sv=() __svn=() __svp=() __svk=() __svd=() __sf=() __sfn=()
  local __word="" __in=0 __q="" __c __nxt __cont=0
  local rdt_ps_piped=0 rdt_ps_dec=0 rdt_ps_lvl_dec=0 rdt_ps_pipe_dec=0 rdt_ps_after_pipe=0
  local rdt_ps_item=0 rdt_ps_lvl_item=0 rdt_ps_call=0 rdt_ps_nst=0 rdt_ps_pass=0 rdt_ps_feed_in=0
  local -a rdt_ps_feed=() rdt_ps_grp=()

  rdt_ps_flush_word() {
    if ((__in)); then
      __words+=("$__word")
    fi
    __word=""
    __in=0
  }
  rdt_ps_end_stmt() {
    rdt_ps_flush_word
    if ((${#__words[@]})); then
      if ((rdt_ps_call)); then
        rdt_ps_call=0
        rdt_ps_call_arg "${__words[0]}" "${__words[1]-}"
      fi
      rdt_ps_decoded "${__words[@]}"
      rdt_ps_statement "${__words[@]}"
      if ((! rdt_ps_pass)); then
        rdt_ps_feed=("${__words[@]}")
        rdt_ps_feed_in=$rdt_ps_piped
      fi
      ((rdt_ps_item && ! rdt_ps_piped)) && rdt_ps_lvl_item=1
      ((rdt_ps_nst < 2)) && rdt_ps_nst=$((rdt_ps_nst + 1))
      __words=()
      rdt_ps_piped=0 rdt_ps_item=0 rdt_ps_pass=0
    fi
  }
  rdt_ps_open() {
    rdt_ps_flush_word
    ((${#__svn[@]} < MAX_SUBST_DEPTH)) || rdt_block "nesting-too-deep"
    local __call=0 __nw=${#__words[@]}
    if [[ "$1" == "(" ]] && ((__nw)); then
      # shellcheck disable=SC2016  # literal `$_` and `$PSItem` member calls
      case "${__words[__nw - 1],,}" in
        *']::delete') __call=1 ;;
        '$_.delete' | '$psitem.delete') rdt_ps_lvl_item=1 ;;
        .delete)
          if ((__nw > 1)) && [[ "${__words[__nw - 2]}" == "(" ]]; then
            rdt_ps_list_judge 0 ${rdt_ps_grp[@]+"${rdt_ps_grp[@]}"} || rdt_block "pipeline-target"
          fi
          ;;
        *) ;;
      esac
    fi
    if ((__nw)); then
      __sv+=("${__words[@]}")
    fi
    __svn+=("$__nw")
    __svp+=("$rdt_ps_piped")
    __svk+=("$1")
    __svd+=("$rdt_ps_dec$rdt_ps_lvl_dec$rdt_ps_pipe_dec$rdt_ps_after_pipe$rdt_ps_item$rdt_ps_lvl_item$rdt_ps_call$rdt_ps_nst$rdt_ps_feed_in")
    __sfn+=("${#rdt_ps_feed[@]}")
    if ((${#rdt_ps_feed[@]})); then
      __sf+=("${rdt_ps_feed[@]}")
    fi
    __words=()
    rdt_ps_feed=()
    rdt_ps_piped=0
    rdt_ps_dec=0 rdt_ps_lvl_dec=0 rdt_ps_pipe_dec=0 rdt_ps_after_pipe=0
    rdt_ps_item=0 rdt_ps_lvl_item=0 rdt_ps_call=$__call rdt_ps_nst=0 rdt_ps_feed_in=0
  }
  rdt_ps_close() {
    rdt_ps_end_stmt
    local __k=${#__svn[@]} __cnt __tot __kind __d
    ((__k)) || return 0
    rdt_ps_grp=()
    ((rdt_ps_nst == 1)) && rdt_ps_grp=(${rdt_ps_feed[@]+"${rdt_ps_feed[@]}"})
    __cnt=${__svn[__k - 1]}
    __kind=${__svk[__k - 1]}
    __tot=${#__sv[@]}
    if ((__cnt)); then
      __words=("${__sv[@]:__tot-__cnt:__cnt}")
      __sv=("${__sv[@]:0:__tot-__cnt}")
    else
      __words=()
    fi
    __cnt=${__sfn[__k - 1]}
    __tot=${#__sf[@]}
    if ((__cnt)); then
      rdt_ps_feed=("${__sf[@]:__tot-__cnt:__cnt}")
      __sf=("${__sf[@]:0:__tot-__cnt}")
    else
      rdt_ps_feed=()
    fi
    rdt_ps_piped=${__svp[__k - 1]}
    __d=${__svd[__k - 1]}
    rdt_ps_dec=$((${__d:0:1} | rdt_ps_lvl_dec))
    rdt_ps_item=$((${__d:4:1} | rdt_ps_lvl_item))
    rdt_ps_lvl_dec=${__d:1:1}
    rdt_ps_pipe_dec=${__d:2:1}
    rdt_ps_after_pipe=${__d:3:1}
    rdt_ps_lvl_item=${__d:5:1}
    rdt_ps_call=${__d:6:1}
    rdt_ps_nst=${__d:7:1}
    rdt_ps_feed_in=${__d:8:1}
    unset "__svn[__k - 1]" "__svp[__k - 1]" "__svk[__k - 1]" "__svd[__k - 1]" "__sfn[__k - 1]"
    __words+=("$__kind")
    if [[ "$__kind" == "{" ]]; then
      case "${__words[0],,}" in
        if | elseif | else | foreach | for | while | do | until | switch | try | catch | finally | \
          trap | function | filter | workflow | param | begin | process | end | dynamicparam)
          rdt_ps_end_stmt
          ;;
        *) ;;
      esac
    fi
  }

  while ((__i < __n)); do
    __c="${__s:__i:1}"
    if ((__i + 1 < __n)); then
      __nxt="${__s:__i+1:1}"
    else
      __nxt=""
    fi
    if [[ -n "$__q" ]]; then
      if [[ "$__q" == "'" ]]; then
        if [[ "$__c" == "'" ]]; then
          if [[ "$__nxt" == "'" ]]; then
            __word+="'"
            __i=$((__i + 1))
          else
            __q=""
          fi
        elif [[ "$__c" == '$' && -n "$RDT_PS_LIT" ]]; then
          __word+="$RDT_PS_LIT"
        else
          __word+="$__c"
        fi
      elif [[ "$__q" == '}' ]]; then
        if [[ "$__c" == '`' ]] && ((__i + 1 < __n)); then
          __word+="$__nxt"
          __i=$((__i + 1))
        else
          __word+="$__c"
          [[ "$__c" == '}' ]] && __q=""
        fi
      else
        if [[ "$__c" == '`' ]] && ((__i + 1 < __n)); then
          if [[ "$__nxt" == '$' && -n "$RDT_PS_LIT" ]]; then
            __word+="$RDT_PS_LIT"
          else
            __word+="$__nxt"
          fi
          __i=$((__i + 1))
        elif [[ "$__c" == '"' ]]; then
          __q=""
        else
          __word+="$__c"
        fi
      fi
      __in=1
      __i=$((__i + 1))
      continue
    fi
    if [[ "$__c" == '`' ]] && ((__i + 1 < __n)); then
      if [[ "$__nxt" == $'\n' || "$__nxt" == $'\r' ]]; then
        __i=$((__i + 2))
        [[ "$__nxt" == $'\r' && "${__s:__i:1}" == $'\n' ]] && __i=$((__i + 1))
        continue
      fi
      if [[ "$__nxt" == '$' && -n "$RDT_PS_LIT" ]]; then
        __word+="$RDT_PS_LIT"
      else
        __word+="$__nxt"
      fi
      __in=1
      __cont=0
      __i=$((__i + 2))
      continue
    fi
    [[ "$__c" == [[:space:]] ]] || __cont=0
    case "$__c" in
      "'")
        __q="'"
        __in=1
        ;;
      '"')
        __q='"'
        __in=1
        ;;
      '#')
        if ((__in == 0)); then
          while ((__i < __n)) && [[ "${__s:__i:1}" != $'\n' && "${__s:__i:1}" != $'\r' ]]; do
            __i=$((__i + 1))
          done
          continue
        else
          __word+="#"
        fi
        ;;
      '$')
        if [[ "$__nxt" != '(' ]]; then
          __in=1
          if [[ "$__nxt" == '{' ]]; then
            __word+="\${"
            __q='}'
            __i=$((__i + 1))
          else
            __word+='$'
          fi
        fi
        ;;
      ',')
        __word+=","
        __in=1
        __cont=1
        ;;
      '(' | '{')
        rdt_ps_open "$__c"
        ;;
      ')' | '}')
        rdt_ps_close
        ;;
      $'\n' | $'\r')
        if ((__cont)); then
          rdt_ps_flush_word
        else
          rdt_ps_end_stmt
        fi
        ;;
      '|')
        if [[ "$__nxt" == '|' ]]; then
          rdt_ps_end_stmt
          rdt_ps_piped=0
          __i=$((__i + 1))
        else
          rdt_ps_end_stmt
          rdt_ps_piped=1
          rdt_ps_after_pipe=1
        fi
        ;;
      '&')
        if ((__in == 0)) && { [[ -z "$__nxt" ]] || [[ "$__nxt" == [[:space:]] ]] || [[ "$__nxt" == "'" ]] || [[ "$__nxt" == '"' ]]; }; then
          rdt_ps_flush_word
          __words+=("&")
        elif [[ "$__nxt" == '&' ]]; then
          rdt_ps_end_stmt
          rdt_ps_piped=0
          __i=$((__i + 1))
        else
          rdt_ps_end_stmt
          rdt_ps_piped=0
        fi
        ;;
      ';')
        rdt_ps_end_stmt
        rdt_ps_piped=0
        ;;
      [[:space:]])
        rdt_ps_flush_word
        ;;
      *)
        __word+="$__c"
        __in=1
        ;;
    esac
    __i=$((__i + 1))
  done
  rdt_ps_end_stmt
  while ((${#__svn[@]})); do
    rdt_ps_close
    rdt_ps_end_stmt
  done
}

rdt_ps_run() {
  rdt_ps_walk "$COMMAND"
}
