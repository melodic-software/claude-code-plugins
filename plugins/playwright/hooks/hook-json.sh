# GENERATED from lib/hook-json.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

[[ -n "${_HOOK_UTILS_LOADED:-}" || -n "${_HOOK_JSON_LOADED:-}" ]] && return 0
readonly _HOOK_JSON_LOADED=1

hook::json_escape_to() {
  local __hu_s="$2"
  __hu_s="${__hu_s//\\/\\\\}"
  __hu_s="${__hu_s//\"/\\\"}"
  __hu_s="${__hu_s//$'\n'/\\n}"
  __hu_s="${__hu_s//$'\r'/\\r}"
  __hu_s="${__hu_s//$'\t'/\\t}"
  if [[ "$__hu_s" == *[[:cntrl:]]* ]]; then
    __hu_s="${__hu_s//[$'\001'-$'\010'$'\013'$'\014'$'\016'-$'\037']/}"
  fi
  printf -v "$1" '%s' "$__hu_s"
}

hook::json_escape() {
  local __hu_e
  hook::json_escape_to __hu_e "$1"
  printf '%s' "$__hu_e"
}

if ! declare -F hook::_c_locale >/dev/null 2>&1; then
  hook::_c_locale() {
    local __hu_lc_set=${LC_ALL+x} __hu_lc=${LC_ALL-} __hu_lc_rc=0
    LC_ALL=C
    "$@" || __hu_lc_rc=$?
    if [[ -n "$__hu_lc_set" ]]; then LC_ALL=$__hu_lc; else unset LC_ALL; fi
    return "$__hu_lc_rc"
  }
fi

_HOOK_JSON_PARTS=()
_HOOK_JSON_NT=""
hook::_json_split() {
  local __hu_s="$1" __hu_t __hu_q __hu_n
  ((${#__hu_s} <= 65536)) || return 1
  __hu_t=${__hu_s//"\\\\"/@@}
  __hu_t=${__hu_t//"\\\""/@@}
  _HOOK_JSON_NT=$__hu_t
  __hu_q=${__hu_t//\"/}
  __hu_n=$((${#__hu_t} - ${#__hu_q}))
  ((__hu_n % 2 == 0)) || return 1
  ((__hu_n <= 2000)) || return 1
  local __hu_glob=0
  [[ $- == *f* ]] || __hu_glob=1
  set -f
  local IFS='"'
  # shellcheck disable=SC2206 # splitting on IFS='"' is the whole point
  _HOOK_JSON_PARTS=($__hu_t)
  ((__hu_glob)) && set +f
  ((${#_HOOK_JSON_PARTS[@]} % 2 == 1)) || return 1
  return 0
}

_HOOK_JSON_SK=""
_HOOK_JSON_OFF=()
_HOOK_JSON_SK_TEXT=""
_HOOK_JSON_SK_RC=""
hook::_json_skeleton() {
  local __hu_s="$1" __hu_i __hu_n __hu_part __hu_off=0 __hu_sk="" __hu_g="" __hu_prev __hu_esc __hu_c
  local __hu_rx=1 __hu_partcntrl=1
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32) __hu_rx=0 ;;
    *) ;;
  esac
  local __hu_cntrl='[[:cntrl:]]'
  local __hu_badesc='\\([^/bfnrtu]|$|u(.?.?.?$|[^0-9a-fA-F]|.[^0-9a-fA-F]|..[^0-9a-fA-F]|...[^0-9a-fA-F]))'
  if [[ -n "$_HOOK_JSON_SK_RC" && "$__hu_s" == "$_HOOK_JSON_SK_TEXT" ]]; then
    return "$_HOOK_JSON_SK_RC"
  fi
  _HOOK_JSON_SK_TEXT=$__hu_s
  _HOOK_JSON_SK_RC=1
  hook::_json_split "$__hu_s" || return 1
  if ((__hu_rx)); then
    [[ "$_HOOK_JSON_NT" =~ $__hu_badesc ]] && return 1
    [[ "$__hu_s" =~ $__hu_cntrl ]] || __hu_partcntrl=0
  fi
  __hu_n=${#_HOOK_JSON_PARTS[@]}
  _HOOK_JSON_OFF=()
  for ((__hu_i = 0; __hu_i < __hu_n; __hu_i++)); do
    __hu_part=${_HOOK_JSON_PARTS[__hu_i]}
    if ((__hu_i % 2 == 0)); then
      __hu_sk+=$__hu_part
      __hu_g+=$__hu_part
    else
      _HOOK_JSON_OFF[__hu_i]=$__hu_off
      if ((__hu_rx)); then
        ((__hu_partcntrl)) && [[ "$__hu_part" =~ $__hu_cntrl ]] && return 1
      else
        [[ "$__hu_part" == *[[:cntrl:]]* ]] && return 1
        if [[ "$__hu_part" == *\\* ]]; then
          __hu_esc=${__hu_part//'\u'[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]/}
          for __hu_c in / b f n r t; do
            __hu_esc=${__hu_esc//"\\$__hu_c"/}
          done
          [[ "$__hu_esc" == *\\* ]] && return 1
        fi
      fi
      __hu_sk+="\"#$__hu_i\""
      __hu_g+='"'
    fi
    __hu_off=$((__hu_off + ${#__hu_part} + 1))
  done
  local __hu_ws=$' \t\n\r'
  local __hu_wsre="[^][{}:,$__hu_ws][$__hu_ws]+[^][{}:,$__hu_ws]"
  [[ "$__hu_g" =~ $__hu_wsre ]] && return 1
  __hu_g=${__hu_g//[$__hu_ws]/}
  local __hu_sc=${__hu_g//[][\{\}:,]/ }
  local __hu_scre='^ *(("|true|false|null|-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][-+]?[0-9]+)?) +)*$'
  [[ "$__hu_sc " =~ $__hu_scre ]] || return 1
  ((${#__hu_g} <= 8192)) || return 1
  __hu_g=${__hu_g//[^\]\[\{\}:,\"]/v}
  while [[ "$__hu_g" == *vv* ]]; do __hu_g=${__hu_g//vv/v}; done
  __hu_g="<k:${__hu_g//\"/s}>"
  __hu_g=${__hu_g//s,/v,}
  __hu_g=${__hu_g//s\]/v]}
  __hu_g=${__hu_g//s\}/v\}}
  __hu_g=${__hu_g//s>/v>}
  while :; do
    __hu_prev=$__hu_g
    __hu_g=${__hu_g//k:v/K}
    __hu_g=${__hu_g//s:v/m}
    while [[ "$__hu_g" == *v,v* ]]; do __hu_g=${__hu_g//v,v/v}; done
    while [[ "$__hu_g" == *m,m* ]]; do __hu_g=${__hu_g//m,m/m}; done
    __hu_g=${__hu_g//\{m\}/v}
    __hu_g=${__hu_g//\{\}/v}
    __hu_g=${__hu_g//\[v\]/v}
    __hu_g=${__hu_g//\[\]/v}
    [[ "$__hu_g" != "$__hu_prev" ]] || break
  done
  [[ "$__hu_g" == '<K>' ]] || return 1
  _HOOK_JSON_SK=${__hu_sk//[$' \t\n\r']/}
  _HOOK_JSON_SK_RC=0
  return 0
}

hook::_json_object_proven() {
  [[ "${LC_ALL-}" == C ]] || {
    hook::_c_locale hook::_json_object_proven "$@"
    return
  }
  hook::_json_skeleton "$1" && [[ "$_HOOK_JSON_SK" == \{* ]]
}

hook::json_unescape_to() {
  local __hu_raw="$2" __hu_out="" __hu_pre __hu_c __hu_hex __hu_oct __hu_ch
  while [[ "$__hu_raw" == *\\* ]]; do
    __hu_pre=${__hu_raw%%\\*}
    __hu_out+=$__hu_pre
    __hu_raw=${__hu_raw:${#__hu_pre}+1}
    __hu_c=${__hu_raw:0:1}
    __hu_raw=${__hu_raw:1}
    case "$__hu_c" in
      '"') __hu_out+='"' ;;
      "\\") __hu_out+="\\" ;;
      '/') __hu_out+='/' ;;
      b) __hu_out+=$'\b' ;; # portability-ok: bash ANSI-C backspace byte, not a GNU grep word boundary
      f) __hu_out+=$'\f' ;;
      n) __hu_out+=$'\n' ;;
      r) __hu_out+=$'\r' ;;
      t) __hu_out+=$'\t' ;;
      u)
        __hu_hex=${__hu_raw:0:4}
        [[ "$__hu_hex" =~ ^00[0-7][0-9a-fA-F]$ ]] || return 1
        [[ "$__hu_hex" == 0000 ]] && return 1
        __hu_raw=${__hu_raw:4}
        printf -v __hu_oct '%03o' "$((16#$__hu_hex))"
        printf -v __hu_ch '%b' "\\0$__hu_oct"
        __hu_out+=$__hu_ch
        ;;
      *) return 1 ;;
    esac
  done
  __hu_out+=$__hu_raw
  printf -v "$1" '%s' "$__hu_out"
}

hook::_key_depth_is_one() {
  local __hu_pre=${_HOOK_JSON_SK%%\"#"$1"\"*}
  local __hu_open=${__hu_pre//[^\{\[]/} __hu_close=${__hu_pre//[^\}\]]/}
  ((${#__hu_open} - ${#__hu_close} == 1))
}

hook::_fast_file_path_to() {
  [[ "${LC_ALL-}" == C ]] || {
    hook::_c_locale hook::_fast_file_path_to "$@"
    return
  }
  local __hu_s="$2" __hu_i __hu_n __hu_part __hu_body __hu_ti=-1 __hu_fp=-1 __hu_m __hu_re __hu_file
  hook::_json_skeleton "$__hu_s" || return 2
  [[ "$_HOOK_JSON_SK" == \{* ]] || return 2
  __hu_n=${#_HOOK_JSON_PARTS[@]}
  for ((__hu_i = 1; __hu_i < __hu_n; __hu_i += 2)); do
    __hu_part=${_HOOK_JSON_PARTS[__hu_i]}
    ((${#__hu_part} <= 60)) || continue
    if [[ "$__hu_part" == *@* ]]; then
      __hu_body=${__hu_s:${_HOOK_JSON_OFF[__hu_i]}:${#__hu_part}}
    else
      __hu_body=$__hu_part
    fi
    if [[ "$__hu_body" == *\\* ]]; then
      hook::json_unescape_to __hu_body "$__hu_body" || continue
    fi
    case "$__hu_body" in
      tool_input)
        ((__hu_ti < 0)) || return 2
        __hu_ti=$__hu_i
        ;;
      file_path)
        ((__hu_fp < 0)) || return 2
        __hu_fp=$__hu_i
        ;;
      *) ;;
    esac
  done
  ((__hu_fp >= 0)) || return 1
  ((__hu_ti >= 0)) || return 1
  __hu_re="(^|[{,])\"#$__hu_ti\":\\{([^][{}]*)\\}"
  [[ "$_HOOK_JSON_SK" =~ $__hu_re ]] || return 2
  __hu_body=${BASH_REMATCH[2]}
  hook::_key_depth_is_one "$__hu_ti" || return 2
  __hu_re="(^|,)\"#$__hu_fp\":\"#([0-9]+)\"(,|$)"
  if [[ "$__hu_body" =~ $__hu_re ]]; then
    __hu_m=${BASH_REMATCH[2]}
  elif [[ "$__hu_body" == *\"#$__hu_fp\"* ]]; then
    return 2
  else
    return 1
  fi
  __hu_file=${__hu_s:${_HOOK_JSON_OFF[__hu_m]}:${#_HOOK_JSON_PARTS[__hu_m]}}
  if [[ "$__hu_file" == *\\* ]]; then
    hook::json_unescape_to __hu_file "$__hu_file" || return 2
  fi
  __hu_file=${__hu_file//$'\r'/}
  while [[ "$__hu_file" == *$'\n' ]]; do
    __hu_file=${__hu_file%$'\n'}
  done
  printf -v "$1" '%s' "$__hu_file"
  return 0
}

# hook::_fast_fields indexes with local -A, and associative arrays need bash 4.0:
# https://tiswww.case.edu/php/chet/bash/NEWS
hook::_fast_fields_supported() {
  ((BASH_VERSINFO[0] >= 4))
}

hook::_fast_fields() {
  [[ "${LC_ALL-}" == C ]] || {
    hook::_c_locale hook::_fast_fields "$@"
    return
  }
  local __hu_s="$1"
  shift
  ((${#__hu_s} <= 4096)) || return 2
  local -a __hu_k1=() __hu_k2=() __hu_df=()
  local __hu_f __hu_i __hu_n __hu_part __hu_body __hu_re __hu_raw __hu_val __hu_j __hu_nil
  local __hu_ident='[A-Za-z_][A-Za-z0-9_]*'
  local __hu_cap=0
  __hu_re="^\\.($__hu_ident)(\\.($__hu_ident))?( // false \\| tostring)?\$"
  for __hu_f in "$@"; do
    [[ "$__hu_f" =~ $__hu_re ]] || return 2
    __hu_k1+=("${BASH_REMATCH[1]}")
    __hu_k2+=("${BASH_REMATCH[3]}")
    __hu_df+=("${BASH_REMATCH[4]:+1}")
    ((${#BASH_REMATCH[1]} > __hu_cap)) && __hu_cap=${#BASH_REMATCH[1]}
    ((${#BASH_REMATCH[3]} > __hu_cap)) && __hu_cap=${#BASH_REMATCH[3]}
  done
  __hu_cap=$((__hu_cap * 6))
  hook::_json_skeleton "$__hu_s" || return 2
  [[ "$_HOOK_JSON_SK" == \{* ]] || return 2
  local -A __hu_idx=()
  local -A __hu_want=()
  for __hu_f in "${__hu_k1[@]}" "${__hu_k2[@]}"; do
    [[ -n "$__hu_f" ]] && __hu_want[$__hu_f]=1
  done
  __hu_n=${#_HOOK_JSON_PARTS[@]}
  for ((__hu_i = 1; __hu_i < __hu_n; __hu_i += 2)); do
    __hu_part=${_HOOK_JSON_PARTS[__hu_i]}
    ((${#__hu_part} <= __hu_cap)) || continue
    if [[ "$__hu_part" == *@* ]]; then
      __hu_body=${__hu_s:${_HOOK_JSON_OFF[__hu_i]}:${#__hu_part}}
    else
      __hu_body=$__hu_part
    fi
    if [[ "$__hu_body" == *\\* ]]; then
      hook::json_unescape_to __hu_body "$__hu_body" || continue
    fi
    [[ -n "$__hu_body" && -n "${__hu_want[$__hu_body]+x}" ]] || continue
    if [[ -n "${__hu_idx[$__hu_body]+x}" ]]; then
      __hu_idx[$__hu_body]=-1
    else
      __hu_idx[$__hu_body]=$__hu_i
    fi
  done
  local -a __hu_vals=()
  local __hu_ti __hu_fi __hu_tok
  for ((__hu_j = 0; __hu_j < ${#__hu_k1[@]}; __hu_j++)); do
    __hu_nil=${__hu_df[__hu_j]:+false}
    __hu_ti=${__hu_idx[${__hu_k1[__hu_j]}]--2}
    ((__hu_ti != -1)) || return 2
    if ((__hu_ti == -2)); then
      __hu_vals+=("$__hu_nil")
      continue
    fi
    __hu_re="(^|[{,])\"#$__hu_ti\":(\"#[0-9]+\"|\\{[^][{}]*\\}|null|true|false|[-0-9][^,}]*|\\[|\\{)"
    if ! [[ "$_HOOK_JSON_SK" =~ $__hu_re ]]; then
      __hu_vals+=("$__hu_nil")
      continue
    fi
    __hu_tok=${BASH_REMATCH[2]}
    if ! hook::_key_depth_is_one "$__hu_ti"; then
      __hu_vals+=("$__hu_nil")
      continue
    fi
    if [[ -n "${__hu_k2[__hu_j]}" ]]; then
      case "$__hu_tok" in
        null) __hu_vals+=("$__hu_nil") && continue ;;
        \{*\}) ;;
        *) return 2 ;;
      esac
      __hu_fi=${__hu_idx[${__hu_k2[__hu_j]}]--2}
      ((__hu_fi != -1)) || return 2
      if ((__hu_fi == -2)); then
        __hu_vals+=("$__hu_nil")
        continue
      fi
      __hu_body=${__hu_tok:1:${#__hu_tok}-2}
      __hu_re="(^|,)\"#$__hu_fi\":(\"#[0-9]+\"|null|true|false|[-0-9][^,]*)(,|\$)"
      if ! [[ "$__hu_body" =~ $__hu_re ]]; then
        __hu_vals+=("$__hu_nil")
        continue
      fi
      __hu_tok=${BASH_REMATCH[2]}
    fi
    case "$__hu_tok" in
      \"#*) __hu_raw=${__hu_tok:2:${#__hu_tok}-3} ;;
      null) __hu_vals+=("$__hu_nil") && continue ;;
      true | false)
        [[ -n "${__hu_df[__hu_j]}" ]] || return 2
        __hu_vals+=("$__hu_tok") && continue
        ;;
      *) return 2 ;;
    esac
    __hu_val=${__hu_s:${_HOOK_JSON_OFF[__hu_raw]}:${#_HOOK_JSON_PARTS[__hu_raw]}}
    if [[ "$__hu_val" == *\\* ]]; then
      local __hu_bs=${__hu_val//[^\\]/}
      ((${#__hu_bs} <= 32)) || return 2
      hook::json_unescape_to __hu_val "$__hu_val" || return 2
    fi
    __hu_val=${__hu_val//$'\r'/}
    __hu_vals+=("$__hu_val")
  done
  HOOK_JQ_FIELDS=("${__hu_vals[@]}")
  HOOK_JQ_FIELDS_NUL=0
  return 0
}

hook::_print_nul_joined() {
  local __hu_first=1 __hu_c
  for __hu_c in "$@"; do
    ((__hu_first)) || printf '\0'
    __hu_first=0
    printf '%s' "$__hu_c"
  done
}

hook::json_compact_to() {
  [[ "${LC_ALL-}" == C ]] || {
    hook::_c_locale hook::json_compact_to "$@"
    return
  }
  local __hu_s="$2" __hu_out="" __hu_i __hu_part __hu_n
  hook::_json_skeleton "$__hu_s" || return 1
  [[ "$_HOOK_JSON_SK" == \{*\} ]] || return 1
  local __hu_num='[0-9][.eE]|[0-9]{16}'
  [[ "$_HOOK_JSON_SK" =~ $__hu_num ]] && return 1
  __hu_n=${#_HOOK_JSON_PARTS[@]}
  for ((__hu_i = 0; __hu_i < __hu_n; __hu_i++)); do
    __hu_part=${_HOOK_JSON_PARTS[__hu_i]}
    if ((__hu_i % 2 == 0)); then
      __hu_out+=${__hu_part//[$' \t\n\r']/}
    else
      if [[ "$__hu_part" == *\\* ]]; then
        [[ "$__hu_part" == *'\u'* || "$__hu_part" == *'\/'* ]] && return 1
        [[ "$__hu_part" == *\\[!bfnrt]* ]] && return 1
      fi
      __hu_out+="\"${__hu_s:${_HOOK_JSON_OFF[__hu_i]}:${#__hu_part}}\""
    fi
  done
  printf -v "$1" '%s' "$__hu_out"
}

hook::json_escape_jq_to() {
  local __hu_s="$2" __hu_i __hu_c __hu_oct __hu_hex
  __hu_s="${__hu_s//\\/\\\\}"
  __hu_s="${__hu_s//\"/\\\"}"
  if [[ "$__hu_s" == *[[:cntrl:]]* ]]; then
    __hu_s="${__hu_s//$'\n'/\\n}"
    __hu_s="${__hu_s//$'\r'/\\r}"
    __hu_s="${__hu_s//$'\t'/\\t}"
    __hu_s="${__hu_s//$'\b'/\\b}" # portability-ok: bash ANSI-C backspace byte and the JSON \b escape, not a GNU grep word boundary
    __hu_s="${__hu_s//$'\f'/\\f}"
    for __hu_i in 1 2 3 4 5 6 7 11 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 127; do
      printf -v __hu_oct '%03o' "$__hu_i"
      printf -v __hu_c '%b' "\\0$__hu_oct"
      [[ "$__hu_s" == *"$__hu_c"* ]] || continue
      printf -v __hu_hex '%04x' "$__hu_i"
      __hu_s="${__hu_s//"$__hu_c"/\\u$__hu_hex}"
    done
  fi
  printf -v "$1" '%s' "$__hu_s"
}

hook::json_str_object_to() {
  local __hu_dest="$1"
  shift
  local __hu_out="" __hu_ek __hu_ev
  while (($# >= 2)); do
    hook::json_escape_jq_to __hu_ek "$1"
    hook::json_escape_jq_to __hu_ev "$2"
    shift 2
    __hu_out+="${__hu_out:+,}\"$__hu_ek\":\"$__hu_ev\""
  done
  printf -v "$__hu_dest" '{%s}' "$__hu_out"
}

hook::json_complete() {
  [[ "${1: -4}" == *"}"* ]] || return 1
  command -v jq >/dev/null 2>&1 || return 1
  printf '%s' "$1" | jq -e . >/dev/null 2>&1
}

hook::jq_field() {
  local field
  field=$(printf '%s' "$1" | jq -r "(${2} // empty)"' | gsub("\r";"")' 2>/dev/null)
  [[ -n "$field" ]] || return 1
  printf '%s' "$field"
}

# shellcheck disable=SC2034  # result globals are consumed by the sourcing hook, not this file
hook::jq_fields() {
  hook::jq_fields_uncached "$@"
}

# shellcheck disable=SC2034  # result globals are consumed by the sourcing hook, not this file
hook::jq_fields_uncached() {
  local input="$1"
  shift
  HOOK_JQ_FIELDS=()
  HOOK_JQ_FIELDS_NUL=0
  (($#)) || return 1
  command -v jq >/dev/null 2>&1 || return 1
  if hook::_fast_fields_supported && hook::_fast_fields "$input" "$@"; then
    return 0
  fi
  HOOK_JQ_FIELDS=()
  HOOK_JQ_FIELDS_NUL=0
  local prog="" filter
  for filter in "$@"; do
    [[ -n "$prog" ]] && prog+=","
    prog+="((${filter}) // \"\" | tostring)"
  done
  prog="[$prog]"
  prog+=' | ((if (map(explode | index(0) != null) | any) then "1" else "0" end),'
  prog+=' (.[] | split("\u0000") | join("")))'
  prog+=" | (., \"\\u0000\")"
  local -a values=()
  local v clean
  # read -d '', not mapfile -d, which needs bash 4.4:
  # https://tiswww.case.edu/php/chet/bash/NEWS
  while IFS= read -r -d '' v; do
    clean="${v//$'\r'/}"
    values+=("$clean")
  done < <(printf '%s' "$input" | jq -j "$prog" 2>/dev/null)
  ((${#values[@]} == $# + 1)) || return 2
  HOOK_JQ_FIELDS_NUL="${values[0]}"
  HOOK_JQ_FIELDS=("${values[@]:1}")
}
