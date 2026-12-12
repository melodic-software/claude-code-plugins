# shellcheck shell=bash

[[ -n "${_RDT_MOD_PS_SHELLS_LOADED:-}" ]] && return 0
_RDT_MOD_PS_SHELLS_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_ps_wd() {
  ((RDT_ARM)) || return 0
  local __wd_u=$rdt_cd_unknown
  rdt_add_origin "$1" 0
  rdt_cd_unknown=$__wd_u
}

rdt_ps_select() {
  local __v __n="" __re='^[0-9,]+$'
  for __v in "$@"; do
    [[ "$__v" =~ $__re ]] && continue
    [[ "$__v" == -?* ]] || return 1
    rdt_ps_pick_to __n "$__v" first last skip skiplast unique index wait
    [[ -n "$__n" ]] || return 1
  done
  return 0
}

rdt_ps_call_arg() {
  local __ca="$1"
  # shellcheck disable=SC2016  # a literal `$(` grouping
  case "$__ca" in
    '(' | '{' | '@' | '('* | '$('* | '@('*)
      rdt_block "pipeline-target" "$__ca"
      return 0
      ;;
    *) ;;
  esac
  if [[ "$__ca" != *,* && "${2-}" == "(" ]]; then
    rdt_block "pipeline-target" "$__ca"
    return 0
  fi
  __ca="${__ca%%,*}"
  if [[ -z "$__ca" ]]; then
    rdt_block "empty-operand"
    return 0
  fi
  rdt_ps_operand "$__ca"
}

rdt_ps_nested() {
  # shellcheck disable=SC2034  # rdt_ps_lit_kept is read by rdt_ps_operand in win-cmd.sh
  local __t="$1" rdt_ps_lit_kept=0
  [[ -n "$RDT_PS_LIT" ]] && __t="${__t//"$RDT_PS_LIT"/\$}"
  local rdt_depth=$((rdt_depth + 1))
  ((rdt_depth > MAX_SEGMENT_DEPTH)) && rdt_block "nesting-too-deep-launcher"
  rdt_scanned=$((rdt_scanned + ${#__t}))
  ((rdt_scanned > MAX_COMMAND_LEN)) && rdt_block "eval-too-long"
  rdt_ps_walk "$__t"
}

rdt_ps_b64_utf16_to() {
  local __bd_dest="$1" __bd_in="${2//[[:space:]]/}" __bd_out="" __bd_c __bd_pre __bd_x
  local __bd_al='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
  local __bd_re='^[A-Za-z0-9+/]+={0,2}$'
  local -i __bd_acc=0 __bd_bits=0 __bd_lo=-1 __bd_b=0 __bd_i
  [[ "$__bd_in" =~ $__bd_re ]] || return 1
  __bd_in="${__bd_in%%=*}"
  for ((__bd_i = 0; __bd_i < ${#__bd_in}; __bd_i++)); do
    __bd_c="${__bd_in:__bd_i:1}"
    __bd_pre="${__bd_al%%"$__bd_c"*}"
    ((${#__bd_pre} < 64)) || return 1
    __bd_acc=$(((__bd_acc << 6) | ${#__bd_pre}))
    __bd_bits=$((__bd_bits + 6))
    ((__bd_bits >= 8)) || continue
    __bd_bits=$((__bd_bits - 8))
    __bd_b=$(((__bd_acc >> __bd_bits) & 255))
    __bd_acc=$((__bd_acc & ((1 << __bd_bits) - 1)))
    if ((__bd_lo < 0)); then
      __bd_lo=$__bd_b
      continue
    fi
    ((__bd_b == 0 && ((__bd_lo >= 32 && __bd_lo < 127) || __bd_lo == 9 || __bd_lo == 10 || __bd_lo == 13))) || return 1
    printf -v __bd_x '%02x' "$__bd_lo"
    # shellcheck disable=SC2059  # the format is the one byte's \x escape
    printf -v __bd_c "\\x$__bd_x"
    __bd_out+="$__bd_c"
    __bd_lo=-1
  done
  ((__bd_lo < 0)) || return 1
  printf -v "$__bd_dest" '%s' "$__bd_out"
}

rdt_ps_shell_from() {
  local -a __sa=("$@")
  local __k=0 __v __n __t="" __full __pos=0
  while ((__k < ${#__sa[@]})); do
    __v="${__sa[__k]}"
    if [[ "$__v" != -* && "$__v" != /?* ]]; then
      if ((__pos == 0)); then
        __pos=1
        __t=""
        for __full in "${__sa[@]:__k}"; do
          __t+="${__t:+ }$__full"
        done
        rdt_ps_nested "$__t"
      fi
      __k=$((__k + 1))
      continue
    fi
    __n="${__v#/}"
    __n="${__n#-}"
    __n="${__n#-}"
    __n="${__n%%:*}"
    __n="${__n,,}"
    __k=$((__k + 1))
    [[ -z "$__n" || "$__n" == "%" ]] && continue
    if [[ "$__n" == cwa || ("$__n" == commandw* && "commandwithargs" == "$__n"*) ]]; then
      ((__k < ${#__sa[@]})) && rdt_ps_nested "${__sa[__k]}"
      return 0
    fi
    if [[ "command" == "$__n"* ]]; then
      __t=""
      for __full in ${__sa[@]+"${__sa[@]:__k}"}; do
        __t+="${__t:+ }$__full"
      done
      [[ -n "$__t" ]] && rdt_ps_nested "$__t"
      return 0
    fi
    if [[ "$__n" == ec || "encodedcommand" == "$__n"* ]]; then
      ((__k < ${#__sa[@]})) || return 0
      rdt_ps_b64_utf16_to __t "${__sa[__k]}" || rdt_block "encoded-unreadable"
      rdt_ps_nested "$__t"
      return 0
    fi
    [[ "file" == "$__n"* ]] && return 0
    if [[ "$__n" == wd || ("$__n" == wo* && "workingdirectory" == "$__n"*) ]]; then
      if ((__k < ${#__sa[@]})); then
        rdt_ps_wd "${__sa[__k]}"
        __k=$((__k + 1))
      fi
      continue
    fi
    case "$__n" in
      ex | ep | w | o | of | inp | if | config | settings | v) __k=$((__k + 1)) ;;
      *)
        for __full in executionpolicy windowstyle outputformat inputformat configurationname \
          configurationfile custompipename settingsfile psconsolefile version encodedarguments; do
          if ((${#__n} >= 3)) && [[ "$__full" == "$__n"* ]]; then
            __k=$((__k + 1))
            break
          fi
        done
        ;;
    esac
  done
  return 0
}

rdt_ps_iex_run() {
  if [[ "$1" != "(" ]]; then
    rdt_ps_nested "$1"
  elif ((${#rdt_ps_grp[@]} == 1)); then
    rdt_ps_nested "${rdt_ps_grp[0]}"
  fi
  return 0
}

rdt_ps_iex() {
  local -a __ia=("$@") __f=()
  local __k=0 __v __n=""
  while ((__k < ${#__ia[@]})); do
    __v="${__ia[__k]}"
    __k=$((__k + 1))
    if [[ "$__v" != -?* ]]; then
      rdt_ps_iex_run "$__v"
      return 0
    fi
    rdt_ps_pick_to __n "$__v" command "${RDT_PS_COMMON[@]}"
    if [[ "$__n" == command ]]; then
      if [[ "$__v" == *:?* ]]; then
        rdt_ps_iex_run "${__v#*:}"
      elif ((__k < ${#__ia[@]})); then
        rdt_ps_iex_run "${__ia[__k]}"
      fi
      return 0
    fi
    rdt_ps_common_val "$__n" && [[ "$__v" != *:* ]] && __k=$((__k + 1))
  done
  ((rdt_ps_piped)) || return 0
  __f=(${rdt_ps_feed[@]+"${rdt_ps_feed[@]}"})
  if ((${#__f[@]} == 1)); then
    rdt_ps_nested "${__f[0]}"
  elif ((${#__f[@]} == 2)); then
    case "${__f[0],,}" in
      write-output | echo | write) rdt_ps_nested "${__f[1]}" ;;
      *) ;;
    esac
  fi
  return 0
}

rdt_ps_start() {
  local rdt_depth=$((rdt_depth + 1))
  ((rdt_depth > MAX_SEGMENT_DEPTH)) && rdt_block "nesting-too-deep-launcher"
  local -a __pa=("$@") __pr=() __pp=()
  local __k=0 __v __n __fp=0 __al=0 __prog="" __line="" rdt_ps_piped=0 rdt_ps_item=0
  local __re='^-[A-Za-z][A-Za-z0-9]*(:|$)'
  while ((__k < ${#__pa[@]})); do
    __v="${__pa[__k]}"
    __k=$((__k + 1))
    __n=""
    if [[ "$__v" =~ $__re ]]; then
      rdt_ps_pick_to __n "$__v" filepath path pspath argumentlist args workingdirectory \
        credential redirectstandarderror redirectstandardinput redirectstandardoutput rse rsi rso \
        windowstyle verb environment wait nonewwindow nnw passthru loaduserprofile lup \
        usenewenvironment whatif wi confirm cf "${RDT_PS_COMMON[@]}"
      case "$__n" in
        filepath | path | pspath | argumentlist | args | workingdirectory) ;;
        credential | redirectstandard* | rse | rsi | rso | windowstyle | verb | environment)
          [[ "$__v" == *:* ]] || __k=$((__k + 1))
          continue
          ;;
        *)
          rdt_ps_common_val "$__n" && [[ "$__v" != *:* ]] && __k=$((__k + 1))
          continue
          ;;
      esac
      if [[ "$__v" == *:?* ]]; then
        __v="${__v#*:}"
      elif ((__k < ${#__pa[@]})); then
        __v="${__pa[__k]}"
        __k=$((__k + 1))
      else
        continue
      fi
    else
      if ((! __fp)); then
        __n=filepath
      elif ((! __al)); then
        __n=argumentlist
      fi
    fi
    case "$__n" in
      filepath | path | pspath)
        __prog="$__v"
        __fp=1
        ;;
      workingdirectory) rdt_ps_wd "$__v" ;;
      argumentlist | args)
        __al=1
        __pr+=("$__v")
        while ((__k < ${#__pa[@]})) && [[ "${__pr[${#__pr[@]} - 1]}" == *, || "${__pa[__k]}" == ,* ]]; do
          __pr+=("${__pa[__k]}")
          __k=$((__k + 1))
        done
        ;;
      *) ;;
    esac
  done
  [[ -n "$__prog" ]] || return 0
  for __v in ${__pr[@]+"${__pr[@]}"}; do
    __line+="${__line:+ }${__v//,/ }"
  done
  rdt_ps_cmd_split_to __pp "$__line"
  rdt_ps_statement "$__prog" ${__pp[@]+"${__pp[@]}"}
}

# shellcheck disable=SC2034  # rdt_ps_pass belongs to rdt_ps_walk in ps-walk.sh
rdt_ps_statement() {
  local -a __w=("$@")
  ((${#__w[@]})) || return 0
  if ((rdt_ps_item && rdt_ps_piped)); then
    rdt_ps_list_judge "$rdt_ps_feed_in" ${rdt_ps_feed[@]+"${rdt_ps_feed[@]}"} || rdt_block "pipeline-target"
  fi
  local __i=0 __cmd
  while ((__i < ${#__w[@]})) && [[ "${__w[__i]}" == "&" ]]; do
    __i=$((__i + 1))
  done
  ((__i < ${#__w[@]})) || return 0
  __cmd="${__w[__i]}"
  __cmd="${__cmd##*\\}"
  __cmd="${__cmd##*/}"
  __cmd="${__cmd,,}"
  __cmd="${__cmd%.exe}"
  __i=$((__i + 1))
  case "$__cmd" in
    remove-item | ri | rm | del | erase) rdt_ps_ri_check "${__w[@]:__i}" ;;
    rd | rmdir)
      rdt_ps_ri_check "${__w[@]:__i}"
      rdt_ps_cmd_rd "$__cmd" "${__w[@]:__i}"
      ;;
    cmd) rdt_ps_cmd_from "${__w[@]:__i}" ;;
    robocopy)
      if ((__i < ${#__w[@]})); then
        rdt_ps_robocopy_check "${__w[@]:__i}"
      fi
      ;;
    move-item | mi | move | mv) rdt_ps_move_check move "${__w[@]:__i}" ;;
    clear-content | clc) rdt_ps_move_check clear "${__w[@]:__i}" ;;
    set-content) rdt_ps_move_check set "${__w[@]:__i}" ;;
    invoke-expression | iex) rdt_ps_iex "${__w[@]:__i}" ;;
    start-process | saps | start) rdt_ps_start "${__w[@]:__i}" ;;
    pwsh | powershell) rdt_ps_shell_from "${__w[@]:__i}" ;;
    bash | sh | zsh | dash | ksh | mksh | wsl) rdt_ps_bash_from "$__cmd" "${__w[@]:__i}" ;;
    where-object | where | '?' | sort-object | sort) ((rdt_ps_piped)) && rdt_ps_pass=1 ;;
    select-object | select) ((rdt_ps_piped)) && rdt_ps_select "${__w[@]:__i}" && rdt_ps_pass=1 ;;
    *) ;;
  esac
  return 0
}

# shellcheck disable=SC2034  # rdt_ps_lvl_dec belongs to rdt_ps_walk in ps-walk.sh
rdt_ps_decoded() {
  local d=$rdt_ps_dec w c=""
  rdt_ps_dec=0
  ((rdt_ps_after_pipe && rdt_ps_pipe_dec)) && d=1
  rdt_ps_after_pipe=0
  for w in "$@"; do
    case "${w,,}" in
      '[convert]::frombase64string' | '[system.convert]::frombase64string') d=1 ;;
      *) ;;
    esac
    [[ -z "$c" && "$w" != "&" ]] && c="$w"
  done
  rdt_ps_pipe_dec=$d
  ((d)) || return 0
  rdt_ps_lvl_dec=1
  c="${c##*\\}"
  c="${c##*/}"
  c="${c,,}"
  c="${c%.exe}"
  [[ "$c" == iex || "$c" == invoke-expression ]] && rdt_block "decoder-sink"
  return 0
}
