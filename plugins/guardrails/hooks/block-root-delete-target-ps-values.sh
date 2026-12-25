# shellcheck shell=bash

[[ -n "${_RDT_MOD_PS_VALUES_LOADED:-}" ]] && return 0
_RDT_MOD_PS_VALUES_LOADED=1

RDT_PV_STATE=new
RDT_PV_CODE=""
RDT_PV_LATER=""
RDT_PV_STR=()
RDT_PV_KIND=()
RDT_PV_OUT=()
RDT_PV_OUT_KIND=each
RDT_PV_MAX=64
RDT_PV_DEPTH=8
RDT_PV_CALLS=0
RDT_PV_CALL_MAX=64
RDT_PV_NAME='[A-Za-z_][A-Za-z0-9_]*'
RDT_PV_AUTO_RE='^(_|args|consolefilename|enabledexperimentalfeatures|error|event[a-z]*|executioncontext|false|foreach|home|host|input|is(coreclr|linux|macos|windows)|lastexitcode|matches|myinvocation|nestedpromptlevel|null|ofs|pid|profile|ps[a-z]*|pwd|sender|shellid|stacktrace|switch|this|true|[a-z]*preference)$'
RDT_PV_ENV_RE='^(TEMP|TMP|TMPDIR|HOME|USERPROFILE|LOCALAPPDATA|APPDATA|PROGRAMDATA|PUBLIC|SYSTEMROOT|WINDIR|SYSTEMDRIVE)$'
RDT_PV_RAW_RE='-variable|variable:|alias:|function:|psvariable|psdefaultparametervalues|sessionstate|executioncontext|runspace|invoke-expression|junction|symboliclink|hardlink|mklink|currentdirectory|--%'
RDT_PV_WORD_RE='(^|[^a-z0-9_$-])(iex|invoke-command|icm|set-alias|sal|new-alias|nal|sv|nv|gv|clv|rv|param|class|workflow|configuration|new-psdrive|ndr|mount|data[[:space:]]+[a-z_][a-z0-9_]*|(function|filter)[[:space:]]+[^[:space:]({]+[[:space:]]*\()([^a-z0-9_-]|$)'
RDT_PV_PARAM_RE='[[:space:]]-((out|error|warning|information|pipeline)v[a-z]*|[a-z]*variable|va(r[a-z]*)?|ov|ev|wv|iv|pv|p|pi[a-z]*)([[:space:]:]|$)'
RDT_PV_SOURCE_RE=$'(^|[;{}(|&=\n])[[:space:]]*\\.[[:space:]"$({]'
RDT_PV_JOIN_RE=$'(^|[;\n])[[:space:]]*(\\||&&|\\.[a-z_]+\\()'
RDT_PV_CALL_RE='\[ref\]|(^|[[:space:],(])@[a-z_]|scriptblock\]|\.[[:space:]]*invoke|[]a-z0-9_)}"?]\.[[:space:]]*["$({]'
RDT_PV_ENV_WRITE_RE='(^|[^$a-z{]|[^$][{])env:|environment(::|[]"'\''])'
RDT_PV_MOVE_RE='(^|[^a-z0-9_$-])(set-location|sl|cd|chdir|push-location|pushd|pop-location|popd)([^a-z0-9_-]|$)'
RDT_PV_COMPUTED_CALL_RE=$'(^|[^&>])&[[:space:]]*[$(]|(^|[;{}(|&=\n])[[:space:]]*[a-z0-9_.:/\\-]+"'
RDT_PV_CALL_STR_RE='&[[:space:]]*"([0-9]+)"'
RDT_PV_REMOVE='remove-item|ri|rm|del|erase|rd|rmdir'
RDT_PV_WRITE='set-item|si|new-item|ni|md|mkdir|clear-item|cli|copy-item|cpi|copy|cp|move-item|mi|move|mv|rename-item|rni|ren|set-content|sc|add-content|ac|clear-content|clc'
RDT_PV_LIST='get-item|gi|get-childitem|gci|ls|dir'
RDT_PV_MOVE='set-location|sl|cd|chdir|push-location|pushd'
RDT_PV_ELEMENT_RE='\][^];{}|]*=|::|\.[[:space:]]*[a-z0-9_]+\('

rdt_pv_string() {
  local -n __ps_at="$1"
  local __ps_t="$2" __ps_q="${2:__ps_at:1}" __ps_c __ps_v="" __ps_k=lit __ps_in __ps_run
  local __ps_re='\$\{?('"$RDT_PV_NAME"')\}?'
  __ps_at=$((__ps_at + 1))
  while :; do
    __ps_run="${__ps_t:__ps_at:64}"
    __ps_run="${__ps_run%%[\'\"\`\$]*}"
    __ps_v+="$__ps_run"
    __ps_at=$((__ps_at + ${#__ps_run}))
    ((__ps_at < ${#__ps_t})) || return 1
    __ps_c="${__ps_t:__ps_at:1}"
    if [[ "$__ps_c" == "$__ps_q" ]]; then
      __ps_at=$((__ps_at + 1))
      [[ "${__ps_t:__ps_at:1}" == "$__ps_q" ]] || break
    elif [[ "$__ps_q" == '"' && "$__ps_c" == '`' ]]; then
      __ps_k=dark
      __ps_at=$((__ps_at + 1))
    elif [[ "$__ps_q" == '"' && "${__ps_t:__ps_at:2}" == '$(' ]]; then
      __ps_k=dark
      __ps_at=$((__ps_at + 2))
      rdt_pv_lex_to __ps_in "$1" "$__ps_t" 1 || return 1
      RDT_PV_LATER+=";$__ps_in;"
      continue
    elif [[ "$__ps_q" == '"' && "$__ps_c" == '$' && "$__ps_k" == lit ]]; then
      __ps_k=open
    fi
    __ps_v+="${__ps_t:__ps_at:1}"
    __ps_at=$((__ps_at + 1))
  done
  RDT_PV_STR+=("$__ps_v")
  RDT_PV_KIND+=("$__ps_k")
  [[ "$__ps_q" == '"' ]] || return 0
  while [[ "$__ps_v" =~ $__ps_re ]]; do
    __ps_v="${__ps_v#*"${BASH_REMATCH[0]}"}"
    RDT_PV_LATER+=";\$${BASH_REMATCH[1]};"
  done
}

rdt_pv_lex_to() {
  local __pl_dest="$1" __pl_ref="$2" __pl_t="$3" __pl_sub="$4" __pl_o="" __pl_c __pl_run __pl_d=0 __pl_w
  local -n __pl_i="$2"
  local RDT_PV_LATER=""
  while ((__pl_i < ${#__pl_t})); do
    __pl_run="${__pl_t:__pl_i:64}"
    __pl_run="${__pl_run%%[!A-Za-z0-9_.:=/\\ -]*}"
    if [[ -n "$__pl_run" ]]; then
      __pl_o+="$__pl_run"
      __pl_i=$((__pl_i + ${#__pl_run}))
      continue
    fi
    __pl_c="${__pl_t:__pl_i:1}"
    case "$__pl_c" in
      "'" | '"')
        rdt_pv_string "$__pl_ref" "$__pl_t" || return 1
        __pl_o+="\"$((${#RDT_PV_STR[@]} - 1))\""
        continue
        ;;
      '`')
        __pl_w="${__pl_t:__pl_i+1:2}"
        [[ "$__pl_w" == $'\n'* || "$__pl_w" == $'\r\n' ]] || return 1
        [[ "$__pl_w" == $'\n'* ]] || __pl_i=$((__pl_i + 1))
        __pl_i=$((__pl_i + 1))
        __pl_c=' '
        ;;
      '#')
        if [[ -z "$__pl_o" || "${__pl_o: -1}" == [[:space:]\;\{\}\(\)\|\&,] ]]; then
          __pl_run="${__pl_t:__pl_i}"
          __pl_run="${__pl_run%%$'\n'*}"
          __pl_i=$((__pl_i + ${#__pl_run}))
          continue
        fi
        [[ "${__pl_o: -1}" == [A-Za-z0-9_./\\-] ]] || return 1
        ;;
      '@') [[ "${__pl_t:__pl_i+1:1}" != [\'\"] ]] || return 1 ;;
      '$')
        if [[ "${__pl_t:__pl_i+1:1}" == '{' ]]; then
          __pl_w="${__pl_t:__pl_i+2}"
          __pl_w="${__pl_w%%\}*}"
          __pl_i=$((__pl_i + ${#__pl_w} + 2))
          [[ "$__pl_w" =~ ^[A-Za-z0-9_:]+$ && "${__pl_t:__pl_i+1:1}" != [A-Za-z0-9_:] ]] || return 1
          __pl_c="\$$__pl_w"
        fi
        ;;
      '(') __pl_d=$((__pl_d + 1)) ;;
      ')')
        if ((__pl_d == 0 && __pl_sub)); then
          __pl_i=$((__pl_i + 1))
          printf -v "$__pl_dest" '%s' "$__pl_o;$RDT_PV_LATER"
          return 0
        fi
        __pl_d=$((__pl_d - 1))
        ;;
      $'\r') __pl_c="" ;;
      ';' | $'\n' | '}')
        if ((__pl_d == 0)) && [[ -n "$RDT_PV_LATER" ]]; then
          __pl_o+=";$RDT_PV_LATER"
          RDT_PV_LATER=""
        fi
        ;;
      '{' | '[' | ']' | ',' | '+' | '*' | '%' | '!' | '?' | '<' | '>' | '|' | '&' | '^' | '~' | $'\t') ;;
      *) return 1 ;;
    esac
    __pl_o+="$__pl_c"
    __pl_i=$((__pl_i + 1))
  done
  ((__pl_sub == 0)) || return 1
  printf -v "$__pl_dest" '%s' "$__pl_o;$RDT_PV_LATER"
}

# shellcheck disable=SC2034,SC2154 # false-positive: the lexer moves "at" through a nameref; COMMAND is set by the guard that sources this file
rdt_pv_ready() {
  local q at=0 cm=$',[ \t]*\n[ \t]*'
  if [[ "$RDT_PV_STATE" != new ]]; then
    [[ "$RDT_PV_STATE" == yes ]]
    return
  fi
  RDT_PV_STATE=no
  RDT_PV_CALLS=0
  [[ ! "${COMMAND,,}" =~ $RDT_PV_RAW_RE ]] || return 1
  for q in $'\xe2\x80\x98' $'\xe2\x80\x99' $'\xe2\x80\x9a' $'\xe2\x80\x9b' $'\xe2\x80\x9c' $'\xe2\x80\x9d' $'\xe2\x80\x9e'; do
    [[ "$COMMAND" != *"$q"* ]] || return 1
  done
  rdt_pv_lex_to RDT_PV_CODE at "$COMMAND" 0 || return 1
  RDT_PV_CODE="${RDT_PV_CODE,,}"
  while [[ "$RDT_PV_CODE" =~ $cm ]]; do
    RDT_PV_CODE="${RDT_PV_CODE/"${BASH_REMATCH[0]}"/, }"
  done
  rdt_pv_call_names || return 1
  for q in "$RDT_PV_WORD_RE" "$RDT_PV_PARAM_RE" "$RDT_PV_SOURCE_RE" "$RDT_PV_JOIN_RE" "$RDT_PV_CALL_RE" "$RDT_PV_COMPUTED_CALL_RE"; do
    [[ ! "$RDT_PV_CODE" =~ $q ]] || return 1
  done
  rdt_pv_writes_known || return 1
  RDT_PV_STATE=yes
}

rdt_pv_call_names() {
  local s="$RDT_PV_CODE" out="" name
  while [[ "$s" =~ $RDT_PV_CALL_STR_RE ]]; do
    [[ "${RDT_PV_KIND[${BASH_REMATCH[1]}]}" == lit ]] || return 1
    name="${RDT_PV_STR[${BASH_REMATCH[1]}],,}"
    out+="${s%%"${BASH_REMATCH[0]}"*}& ${name//[^a-z0-9_.:\/\\-]/_} "
    s="${s#*"${BASH_REMATCH[0]}"}"
  done
  RDT_PV_CODE="$out$s"
}

rdt_pv_writes_known() {
  local code="$RDT_PV_CODE" heads="$RDT_PV_WRITE|$RDT_PV_REMOVE|$RDT_PV_LIST|$RDT_PV_MOVE" pre s head re
  local lead='(^|[^a-z0-9_$.-])' tail='([^a-z0-9_-]|$)' pipe='\|[[:space:]]*(&[[:space:]]*)?([a-z0-9_.-]+\\)?'
  local fed=$'(^|[;{}(|=\n])[[:space:]]*('"$RDT_PV_LIST"$')[[:space:]][^;{}|\n]*'"$pipe\$"
  local named=$'^[ \t]+(-(pat(h)?|l(p|i[a-z]*)?)([: \t]|$)|([^0-9*> \t\n;|&)}-]|[0-9*]+[^0-9*> \t\n;|&)}-]))'
  local dest=$'^[ \t]+-des(t[a-z]*)?([: \t]|$)'
  re="$lead($heads)$tail"
  s="$code"
  pre=""
  while [[ "$s" =~ $re ]]; do
    head="${BASH_REMATCH[2]}"
    pre+="${s%%"${BASH_REMATCH[0]}"*}${BASH_REMATCH[1]}"
    s="${BASH_REMATCH[3]}${s#*"${BASH_REMATCH[0]}"}"
    if [[ "$pre" =~ $pipe$ ]]; then
      if [[ "|$RDT_PV_REMOVE|" == *"|$head|"* ]]; then
        [[ "$pre" =~ $fed ]] || return 1
      elif [[ "|copy-item|cpi|copy|cp|move-item|mi|move|mv|" == *"|$head|"* ]]; then
        [[ "$s" =~ $dest ]] || return 1
      else
        [[ "$s" =~ $named ]] || return 1
      fi
    fi
    rdt_pv_operands_known "$s" || return 1
    pre+="$head"
  done
  s="$code"
  while [[ "$s" == *'>'* ]]; do
    s="${s#*'>'}"
    [[ "$s" == ['>&']* ]] || rdt_pv_operands_known "$s" one || return 1
  done
}

rdt_pv_operands_known() {
  local s="$1" hit v one
  local re_param='^-(va[a-z]*)?[a-z0-9]*:?' re_word='^[a-z0-9_.:/\\~*?%+!^=-]+' re_str='^"([0-9]+)"'
  local re_env="^\\\$env:($RDT_PV_NAME)" re_var="^\\\$($RDT_PV_NAME)" re_sub='^[\\/][a-z0-9_.\\/*-]*'
  while :; do
    s="${s#"${s%%[! $'\t']*}"}"
    RDT_PV_OUT=()
    case "$s" in
      '' | [$';|&)}\n']*) return 0 ;;
      '>&'[0-9]*) s="${s:3}" && continue ;;
      ,*)
        s="${s:1}"
        s="${s#"${s%%[! $'\t\n']*}"}"
        continue
        ;;
      '>'*) s="${s:1}" && continue ;;
      *) ;;
    esac
    if [[ "$s" =~ $re_param ]]; then
      s="${s:${#BASH_REMATCH[0]}}"
      [[ -z "${BASH_REMATCH[1]}" ]] || rdt_pv_skip_value_to s "$s"
      continue
    elif [[ "$s" =~ $re_str ]]; then
      hit="${BASH_REMATCH[0]}"
      v="${BASH_REMATCH[1]}"
      if [[ "${RDT_PV_KIND[v]}" != lit ]]; then
        rdt_pv_text "$v" 0 || return 1
      fi
    elif [[ "$s" =~ $re_env ]]; then
      hit="${BASH_REMATCH[0]}"
      rdt_pv_env_to one "${BASH_REMATCH[1]}" || return 1
      RDT_PV_OUT=("$one")
    elif [[ "$s" =~ $re_var ]]; then
      hit="${BASH_REMATCH[0]}"
      case "${BASH_REMATCH[1]}" in
        true | false | null) ;;
        *) rdt_pv_name "${BASH_REMATCH[1]}" 1 || return 1 ;;
      esac
    elif [[ "$s" =~ $re_word ]]; then
      hit="${BASH_REMATCH[0]}"
    else
      return 1
    fi
    s="${s:${#hit}}"
    for v in ${RDT_PV_OUT[@]+"${RDT_PV_OUT[@]}"}; do
      [[ "$v" =~ ^([A-Za-z]:)?[^:]*$ ]] || return 1
    done
    [[ "$hit" != '$'* || ! "$s" =~ $re_sub ]] || s="${s:${#BASH_REMATCH[0]}}"
    [[ -z "$s" || "$s" == [$' \t\n;|&)},>']* ]] || return 1
    [[ -z "${2-}" ]] || return 0
  done
}

rdt_pv_skip_value_to() {
  local __pk_s="$2" __pk_run __pk_d=0
  __pk_s="${__pk_s#"${__pk_s%%[! $'\t']*}"}"
  while [[ -n "$__pk_s" ]]; do
    __pk_run="${__pk_s%%[$' \t\n;|&(){},>']*}"
    __pk_s="${__pk_s:${#__pk_run}}"
    case "$__pk_s" in
      ['({']*) __pk_d=$((__pk_d + 1)) ;;
      [')}']*)
        ((__pk_d)) || break
        __pk_d=$((__pk_d - 1))
        ;;
      *) ((__pk_d)) || break ;;
    esac
    __pk_s="${__pk_s:1}"
  done
  printf -v "$1" '%s' "$__pk_s"
}

rdt_pv_env_to() {
  local __pe_n="${2^^}" __pe_re
  [[ "$__pe_n" =~ $RDT_PV_ENV_RE ]] || return 1
  [[ ! "${COMMAND,,}" =~ $RDT_PV_ENV_WRITE_RE ]] || return 1
  __pe_re="env:${2,,}\\}?[[:space:]]*([-+*/%?]*=|,[^;"$'\n'"]*=|[[:space:]]in[[:space:]])"
  [[ ! "${COMMAND,,}" =~ $__pe_re && ! "$RDT_PV_CODE" =~ $__pe_re ]] || return 1
  [[ -n "${!__pe_n:-}" ]] || return 1
  printf -v "$1" '%s' "${!__pe_n}"
}

rdt_pv_text() {
  local s="${RDT_PV_STR[$1]}" pre one name a b
  local re_env="^\\\$(env:($RDT_PV_NAME)|\\{env:($RDT_PV_NAME)\\})" re_var="^\\\$(($RDT_PV_NAME)|\\{($RDT_PV_NAME)\\})"
  local -a next=() vals=() sofar=("")
  RDT_PV_OUT=("$s")
  [[ "${RDT_PV_KIND[$1]}" != dark ]] || return 1
  [[ "${RDT_PV_KIND[$1]}" == open ]] || return 0
  while [[ "$s" == *'$'* ]]; do
    rdt_deadline
    pre="${s%%'$'*}"
    s="${s:${#pre}}"
    if [[ "$s" =~ $re_env ]]; then
      name="${BASH_REMATCH[2]}${BASH_REMATCH[3]}"
      s="${s:${#BASH_REMATCH[0]}}"
      rdt_pv_env_to one "$name" || return 1
      vals=("$one")
    elif [[ "$s" =~ $re_var ]]; then
      name="${BASH_REMATCH[2]}${BASH_REMATCH[3]}"
      s="${s:${#BASH_REMATCH[0]}}"
      [[ "$s" != :* ]] || return 1
      rdt_pv_name "$name" $(($2 + 1)) || return 1
      [[ "$RDT_PV_OUT_KIND" == each ]] || return 1
      vals=("${RDT_PV_OUT[@]}")
    else
      return 1
    fi
    next=()
    for a in "${sofar[@]}"; do
      for b in "${vals[@]}"; do next+=("$a$pre$b"); done
    done
    ((${#next[@]} <= RDT_PV_MAX)) || return 1
    sofar=("${next[@]}")
  done
  RDT_PV_OUT=()
  for a in "${sofar[@]}"; do RDT_PV_OUT+=("$a$s"); done
}

rdt_pv_list() {
  local s="$1" end="$2" wrap="" kind=each hit one items=0
  local re_env="^\\\$env:($RDT_PV_NAME)" re_var="^\\\$($RDT_PV_NAME)" re_str='^"([0-9]+)"'
  local -a out=()
  s="${s#"${s%%[![:space:]]*}"}"
  case "$s" in
    '@('*) wrap='@' s="${s:2}" kind=all ;;
    '('*) wrap='(' s="${s:1}" ;;
    *) ;;
  esac
  while :; do
    s="${s#"${s%%[![:space:]]*}"}"
    if [[ "$s" =~ $re_str ]]; then
      hit="${BASH_REMATCH[0]}"
      rdt_pv_text "${BASH_REMATCH[1]}" "$3" || return 1
    elif [[ "$s" =~ $re_env ]]; then
      hit="${BASH_REMATCH[0]}"
      rdt_pv_env_to one "${BASH_REMATCH[1]}" || return 1
      RDT_PV_OUT=("$one")
    elif [[ "$s" =~ $re_var ]]; then
      hit="${BASH_REMATCH[0]}"
      rdt_pv_name "${BASH_REMATCH[1]}" $(($3 + 1)) || return 1
      [[ "$RDT_PV_OUT_KIND" == each ]] || kind=all
    else
      return 1
    fi
    out+=("${RDT_PV_OUT[@]}")
    items=$((items + 1))
    s="${s:${#hit}}"
    s="${s#"${s%%[! $'\t']*}"}"
    if [[ "$wrap" == '@' && "$s" == [$';\n']* ]]; then
      s="${s#"${s%%[! $'\t;\n']*}"}"
      [[ "$s" == ')'* ]] || continue
    fi
    [[ "$s" == ,* ]] || break
    s="${s:1}"
  done
  ((items == 1)) || kind=all
  ((${#out[@]} <= RDT_PV_MAX)) || return 1
  RDT_PV_OUT=("${out[@]}")
  RDT_PV_OUT_KIND="$kind"
  if [[ -n "$wrap" ]]; then
    [[ "$s" == ')'* ]] || return 1
    s="${s:1}"
    s="${s#"${s%%[! $'\t']*}"}"
  fi
  if [[ "$end" == ')' ]]; then
    [[ "$s" == ')'* ]]
    return
  fi
  [[ -z "$s" || "$s" == [$';}\n']* ]]
}

rdt_pv_after_block_to() {
  local __pa_s="$2" __pa_d=0
  while [[ "$__pa_s" == *[{}]* ]]; do
    __pa_s="${__pa_s#"${__pa_s%%[\{\}]*}"}"
    if [[ "$__pa_s" == '{'* ]]; then
      __pa_d=$((__pa_d + 1))
    else
      __pa_d=$((__pa_d - 1))
      ((__pa_d >= 0)) || break
    fi
    __pa_s="${__pa_s:1}"
  done
  ((__pa_d < 0)) || __pa_s=""
  printf -v "$1" '%s' "$__pa_s"
}

rdt_pv_count_to() {
  local __pc_s="$2" __pc_n=0
  while [[ "$__pc_s" =~ $3 ]]; do
    __pc_n=$((__pc_n + 1))
    __pc_s="${__pc_s#*"${BASH_REMATCH[0]}"}"
  done
  printf -v "$1" '%s' "$__pc_n"
}

rdt_pv_name() {
  local n="${1,,}" code="$RDT_PV_CODE" sets loops rest tail re
  local use="\\\$${1,,}([^a-z0-9_]|\$)"
  rdt_deadline
  RDT_PV_CALLS=$((RDT_PV_CALLS + 1))
  ((RDT_PV_CALLS <= RDT_PV_CALL_MAX)) || return 1
  (($2 <= RDT_PV_DEPTH)) || return 1
  [[ ! "$n" =~ $RDT_PV_AUTO_RE ]] || return 1
  for re in ":${n}([^a-z0-9_]|\$)" "\\\$${n}[[:space:]]*[,)][^;|{}"$'\n'"]*="; do
    [[ ! "$code" =~ $re ]] || return 1
  done
  rdt_pv_count_to sets "$code" "\\\$([a-z]+:)?${n}[[:space:]]*(\\?\\?|[-+*/%])?=([^>]|\$)"
  rdt_pv_count_to loops "$code" "foreach[[:space:]]*\\([^)]*\\\$${n}[[:space:]]+in[[:space:]]"
  ((sets + loops == 1)) || return 1
  re="(^|[;{}"$'\n'"])[[:space:]]*\\\$${n}[[:space:]]*="
  ((loops)) && re="(^|[;{}[:space:]])foreach[[:space:]]*\\([[:space:]]*\\\$${n}[[:space:]]+in[[:space:]]"
  [[ "$code" =~ $re ]] || return 1
  rest="${code#*"${BASH_REMATCH[0]}"}"
  [[ ! "${code%%"${BASH_REMATCH[0]}"*}" =~ $use ]] || return 1
  rdt_pv_after_block_to tail "$rest"
  [[ ! "$tail" =~ $use ]] || return 1
  if ((loops)); then
    rdt_pv_list "$rest" ')' "$2" || return 1
    RDT_PV_OUT_KIND=each
  else
    rdt_pv_list "$rest" ';' "$2" || return 1
  fi
  [[ "$RDT_PV_OUT_KIND" == each || ! "$code" =~ $RDT_PV_ELEMENT_RE ]]
}

# shellcheck disable=SC2154 # false-positive: rdt_depth is set by rdt_init_state in state.sh
rdt_ps_known() {
  local v re="^\\\$(($RDT_PV_NAME)|\\{($RDT_PV_NAME)\\})\$"
  ((RDT_ARM && RDT_CWD_NUL == 0 && rdt_depth == 0)) || return 1
  [[ "$1" =~ $re ]] || return 1
  v="${BASH_REMATCH[2]}${BASH_REMATCH[3]}"
  rdt_pv_ready || return 1
  RDT_PV_CALLS=0
  rdt_pv_name "$v" 0 || return 1
  for v in "${RDT_PV_OUT[@]}"; do
    case "${v//\\//}" in
      '' | //* | *' ' | *' /'* | *['$`']* | *[[:cntrl:]]*) return 1 ;;
      [A-Za-z]:/* | /*) ;;
      *:*) return 1 ;;
      *) [[ ! "${COMMAND,,}" =~ $RDT_PV_MOVE_RE ]] || return 1 ;;
    esac
  done
  for v in "${RDT_PV_OUT[@]}"; do rdt_ps_operand "$v"; done
}

rdt_ps_target() {
  rdt_ps_known "$1" || rdt_ps_operand "$1"
}
