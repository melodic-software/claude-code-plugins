# shellcheck shell=bash

[[ -n "${_HOOK_UTILS_LOADED:-}" || -n "${_HOOK_BASH_PARSE_LOADED:-}" ]] && return 0
readonly _HOOK_BASH_PARSE_LOADED=1
_HOOK_BASH_PARSE_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_BASH_PARSE_DIR" == "${BASH_SOURCE[0]}" ]] && _HOOK_BASH_PARSE_DIR=.
[[ "$_HOOK_BASH_PARSE_DIR" == /* || "$_HOOK_BASH_PARSE_DIR" =~ ^[A-Za-z]: ]] || _HOOK_BASH_PARSE_DIR="$PWD/$_HOOK_BASH_PARSE_DIR"

if ! declare -F hook::_c_locale >/dev/null 2>&1; then
  hook::_c_locale() {
    local __hu_lc_set=${LC_ALL+x} __hu_lc=${LC_ALL-} __hu_lc_rc=0
    LC_ALL=C
    "$@" || __hu_lc_rc=$?
    if [[ -n "$__hu_lc_set" ]]; then LC_ALL=$__hu_lc; else unset LC_ALL; fi
    return "$__hu_lc_rc"
  }
fi

hook::ansi_c_decode_to() {
  local __hu_acd_b="${2//%/%%}"
  # shellcheck disable=SC2059 # false-positive: the body IS the format — that is how ANSI-C escapes decode; %-escaped above so it cannot inject a specifier
  printf -v "$1" -- "$__hu_acd_b" 2>/dev/null || printf -v "$1" '%s' ""
}

hook::_bps_chars() {
  [[ "${LC_ALL-}" == C ]] || {
    hook::_c_locale hook::_bps_chars "$@"
    return
  }
  local __hu_s="$1" __hu_n=${#1} __hu_o1 __hu_o2 __hu_j __hu_big __hu_bn __hu_blk __hu_bl
  chars=()
  for ((__hu_o1 = 0; __hu_o1 < __hu_n; __hu_o1 += 4096)); do
    __hu_big=${__hu_s:__hu_o1:4096}
    __hu_bn=${#__hu_big}
    for ((__hu_o2 = 0; __hu_o2 < __hu_bn; __hu_o2 += 64)); do
      __hu_blk=${__hu_big:__hu_o2:64}
      __hu_bl=${#__hu_blk}
      for ((__hu_j = 0; __hu_j < __hu_bl; __hu_j++)); do
        chars+=("${__hu_blk:__hu_j:1}")
      done
    done
  done
}

HOOK_BIND_SPECIAL_RE='^(_.*|.*PATH|BASH.*|COMP.*|READLINE.*|HIST.*|IFS|HOME|PWD|OLDPWD|ENV|SHELL.*|SHLVL|TMPDIR|DIRSTACK|FUNCNAME|GROUPS|UID|EUID|PPID|RANDOM|SRANDOM|SECONDS|LINENO|EPOCHSECONDS|EPOCHREALTIME|OPTARG|OPTIND|REPLY|MAPFILE|PIPESTATUS|GLOBIGNORE|POSIXLY_CORRECT|LANG|LC_.*|TERM|TMOUT)$'

hook::_bps_find_shfmt() {
  hash shfmt 2>/dev/null || { [[ -x "${HOME:-}/.local/bin/shfmt" ]] && hash -p "$HOME/.local/bin/shfmt" shfmt; }
}

hook::bash_binding() {
  HOOK_BIND_KIND=""
  HOOK_BIND_VALUES=()
  HOOK_BIND_IF_FAILED=()
  local __hb_out __hb_sh __hb_x __hb_unknown=0
  local -a __hb_to=()
  [[ "$1" == *'$'[A-Za-z_\{0-9\$]* ]] || return 1
  hook::_bps_find_shfmt || return 1
  hash jq 2>/dev/null || return 1
  __hb_sh=$(hash -t shfmt) || return 1
  command -v timeout >/dev/null 2>&1 && __hb_to=(timeout "${HOOK_BPS_TIMEOUT:-5}")
  __hb_out=$(
    set -o pipefail
    if [[ -n "$HOOK_BPS_ZSH_AS" && "$2" == "$HOOK_BPS_ZSH_FOR" ]]; then printf '%s' "$HOOK_BPS_ZSH_AS"; else printf '%s' "$2"; fi |
      ${__hb_to[@]+"${__hb_to[@]}"} "$__hb_sh" -ln bash --to-json 2>/dev/null |
      { cd "$_HOOK_BASH_PARSE_DIR" && MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' ${__hb_to[@]+"${__hb_to[@]}"} jq -r --arg w "$1" --arg tmp "${TMPDIR:-/tmp}" --arg special "$HOOK_BIND_SPECIAL_RE" --arg uid "$UID" --arg euid "$EUID" --arg writes "$([[ "${3-}" != writes ]] || printf 1)" -f hook-bash-bind.jq 2>/dev/null; }
  ) || return 1
  __hb_out=${__hb_out//$'\r'/}
  [[ -n "$__hb_out" ]] || return 1
  while IFS= read -r __hb_x; do
    if [[ "$__hb_x" == '!'* ]] && ! type -P -- "${__hb_x#!}" >/dev/null; then
      [[ "${3-}" == writes ]] || return 1
      __hb_unknown=1
    fi
    HOOK_BIND_IF_FAILED+=("${__hb_x#=}")
    [[ "$__hb_x" != '!'* ]] || unset 'HOOK_BIND_IF_FAILED[-1]'
  done < <([[ "$__hb_out" != *$'\x02'$'\n'* ]] || printf '%s\n' "${__hb_out#*$'\x02'$'\n'}")
  __hb_out=${__hb_out%%$'\n\x02'*}
  mapfile -t HOOK_BIND_VALUES <<<"$__hb_out"
  # shellcheck disable=SC2034 # false-positive: read by the guards that source this file
  HOOK_BIND_KIND=${HOOK_BIND_VALUES[0]}
  HOOK_BIND_VALUES=("${HOOK_BIND_VALUES[@]:1}")
  if [[ "$HOOK_BIND_KIND" == risky ]]; then
    HOOK_BIND_VALUES=("${HOOK_BIND_VALUES[@]:1}")
    return 1
  fi
  ((__hb_unknown)) && HOOK_BIND_VALUES+=($'\x03')
  ((${#HOOK_BIND_VALUES[@]} > 0))
}

hook::bash_parse_segments() {
  hook::bash_parse_segments_uncached "$@"
}

hook::bash_parse_segments_uncached() {
  hook::bash_parse_segments_shfmt "$1" "$2"
}

HOOK_BPS_JQ=""
IFS= read -r -d '' HOOK_BPS_JQ 2>/dev/null <"$_HOOK_BASH_PARSE_DIR/hook-bash-parse.jq" || :

HOOK_BPS_REWRITE_JQ='include "hook-bash-parse-zsh"; rewrite'
HOOK_BPS_BOTH_BODY=". as \$tree | (\$tree | $HOOK_BPS_JQ), \" 'X' \", (\$tree | bash_words)"
HOOK_BPS_BOTH_JQ="include \"hook-bash-parse-zsh\"; $HOOK_BPS_BOTH_BODY"
HOOK_BPS_ZSH_BOTH_JQ="include \"hook-bash-parse-zsh\"; if length == 2 and .[0] == .[1] and all(.. | objects; .Type != \"ExtGlob\") then .[0] else error end | $HOOK_BPS_BOTH_BODY"

HOOK_BPS_TIMEOUT_MAX=15
HOOK_BPS_TIMEOUT=5
case "${OSTYPE:-}" in
  msys* | cygwin*) HOOK_BPS_TIMEOUT=15 ;;
  *) ;;
esac
[[ "${CLAUDE_PLUGIN_OPTION_SHFMT_PARSE_TIMEOUT_SECONDS-}" =~ ^0*([1-9][0-9]{0,8})(\.[0-9]*)?$ ]] &&
  HOOK_BPS_TIMEOUT=${BASH_REMATCH[1]}

hook::bps_cap_timeout() {
  ((HOOK_BPS_TIMEOUT > $1)) && HOOK_BPS_TIMEOUT=$1
  return 0
}
hook::bps_cap_timeout "$HOOK_BPS_TIMEOUT_MAX"

HOOK_BPS_MAX_PARSES=64

HOOK_BPS_FAIL_OPEN=0

HOOK_BPS_BACKQUOTES=0

HOOK_BPS_ZSH_FOR=""
HOOK_BPS_ZSH_AS=""
HOOK_BPS_ZSH_OUT=""
HOOK_BPS_ZSH_EDITS=""
HOOK_BPS_ZSH_WHY=""
HOOK_BPS_TEXT_AS=""
HOOK_BPS_TEXT_EDITS=""
HOOK_BPS_VALUE_RE=$'\\$[{A-Za-z0-9_@*]'
HOOK_BPS_ASSIGN_RE=$'[]A-Za-z0-9_][+]?=|(^|[^A-Za-z0-9_])(for|set|function)[ \t]|[(][)]|\\$[A-Za-z0-9_@*]+:[A-Za-z]'
HOOK_BPS_BARE_RE=$'\\$[=~^]+[A-Za-z_]'
HOOK_BPS_WORDS_RE=$'(^|[^A-Za-z0-9_./])(eval|trap|alias|emulate|noglob|nocorrect|repeat|sched|zf_rm)[ \t]|(^|[;&|({ \t\n])(=[A-Za-z_]|-[ \t])'
HOOK_BPS_BASH_WORDS_RE=$'(^|[^A-Za-z0-9_./])(eval|trap|alias)[ \t]'

hook::bps_user_shell_runs() {
  HOOK_BPS_ZSH_FOR=$1
  HOOK_BPS_ZSH_AS=""
  HOOK_BPS_ZSH_EDITS=""
}

hook::_bps_mode_to() {
  local __hu_mt=bash __hu_mt_sh="${CLAUDE_CODE_SHELL:-${SHELL:-}}"
  if [[ -n "$HOOK_BPS_ZSH_FOR" && "$2" == "$HOOK_BPS_ZSH_FOR" ]]; then
    [[ "${__hu_mt_sh##*/}" != zsh ]] || __hu_mt=zsh
  elif [[ -n "${HOOK_SHELL_C_ZSH:-}" && "$2" == "${HOOK_SHELL_C_OPERAND-}" ]]; then
    __hu_mt=$HOOK_SHELL_C_ZSH
  fi
  if [[ "$__hu_mt" == zsh ]]; then
    [[ ! "$2" =~ ([sS][hH]_?[wW][oO][rR][dD]_?[sS][pP][lL][iI][tT]|(^|[^A-Za-z0-9_.-])emulate[[:space:]]) ]] || __hu_mt=zsh-split
  fi
  printf -v "$1" '%s' "$__hu_mt"
}

hook::_bps_json() {
  {
    printf '%s' "$2" | {
      shfmt -ln "$1" --to-json <&0 2>/dev/null >&3 &
      printf '%s\n' "$!"
      wait "$!"
      printf '%s\n' "$?"
    } 2>/dev/null | {
      read -r __hu_bs_p
      read -r -t "$3" __hu_bs_rc && exit "$__hu_bs_rc"
      kill "$__hu_bs_p" 2>/dev/null
      exit 142
    }
  } 3>&1
}

hook::_bps_zsh_edit_to() {
  local __hu_ze_t=$2 __hu_ze_s __hu_ze_e __hu_ze_i
  while read -r __hu_ze_s __hu_ze_e __hu_ze_i; do
    __hu_ze_t=${__hu_ze_t:0:__hu_ze_s}$__hu_ze_i${__hu_ze_t:__hu_ze_e}
  done <<<"$3"
  printf -v "$1" '%s' "$__hu_ze_t"
}

hook::_bps_zsh_to() {
  local __hu_zt_left __hu_zt_out __hu_zt_as
  HOOK_BPS_ZSH_WHY=""
  local __hu_zt_marks __hu_zt_mode=$5 __hu_zt_glob=zsh
  [[ "$5" != decimals ]] || __hu_zt_glob=decimals
  [[ "$__hu_zt_glob" == decimals || ("$2" != *[kK][sS][hH]*[gG][lL][oO][bB]* && "$2" != *emulate*) ]] || __hu_zt_glob=bash
  local -a __hu_zt_to=()
  hook::_bps_budget_left __hu_zt_left "$3" "$4" || return 1
  declare -F jq >/dev/null 2>&1 || ! command -v timeout >/dev/null 2>&1 || __hu_zt_to=(timeout "$__hu_zt_left")
  __hu_zt_out=$(
    set -o pipefail
    cd "$_HOOK_BASH_PARSE_DIR" || exit 1
    export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
    hook::_bps_json zsh "$2"$'\n' "$__hu_zt_left" | ${__hu_zt_to[@]+"${__hu_zt_to[@]}"} jq -r -L . --arg mode "$__hu_zt_glob" --argjson marks '{}' "$HOOK_BPS_REWRITE_JQ" 2>/dev/null
  ) || return 1
  __hu_zt_out=${__hu_zt_out//$'\r'/}
  if [[ "$__hu_zt_out" == '!'* ]]; then
    HOOK_BPS_ZSH_WHY=${__hu_zt_out#!}
    return 1
  fi
  HOOK_BPS_ZSH_WHY="a part that bash and zsh read differently"
  __hu_zt_marks=${__hu_zt_out%%$'\n'*}
  __hu_zt_as=$2
  HOOK_BPS_TEXT_EDITS=""
  if [[ "$__hu_zt_out" != "$__hu_zt_marks" ]]; then
    HOOK_BPS_TEXT_EDITS=${__hu_zt_out#*$'\n'}
    hook::_c_locale hook::_bps_zsh_edit_to __hu_zt_as "$2" "$HOOK_BPS_TEXT_EDITS"
  fi
  case "$__hu_zt_mode" in
    bash) __hu_zt_mode=zsh-split ;;
    decimals) __hu_zt_mode=bash ;;
    *) ;;
  esac
  hook::_bps_budget_left __hu_zt_left "$3" "$4" || return 1
  __hu_zt_to=()
  declare -F jq >/dev/null 2>&1 || ! command -v timeout >/dev/null 2>&1 || __hu_zt_to=(timeout "$__hu_zt_left")
  __hu_zt_out=$(
    set -o pipefail
    cd "$_HOOK_BASH_PARSE_DIR" || exit 1
    export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
    for __hu_zt_lang in bash zsh; do
      hook::_bps_budget_left __hu_zt_left "$3" "$4" && hook::_bps_json "$__hu_zt_lang" "$__hu_zt_as" "$__hu_zt_left" || exit 1
    done | ${__hu_zt_to[@]+"${__hu_zt_to[@]}"} jq -sj -L . --arg mode "$__hu_zt_mode" --argjson marks "$__hu_zt_marks" "$HOOK_BPS_ZSH_BOTH_JQ" 2>/dev/null
  ) || return 1
  __hu_zt_out=${__hu_zt_out%$'\r'}
  HOOK_BPS_TEXT_AS=$__hu_zt_as
  HOOK_BPS_ZSH_WHY=""
  printf -v "$1" '%s' "$__hu_zt_out"
}

hook::_bps_zsh_why() {
  HOOK_BPS_FAIL+="; it parses as zsh, but the guards do not read $HOOK_BPS_ZSH_WHY there. Write that part in bash syntax"
}

HOOK_BPS_MEMO=0
HOOK_BPS_MEMO_KEY=()
HOOK_BPS_MEMO_MODE=()
HOOK_BPS_MEMO_VAL=()
hook::_bps_shfmt_to() {
  local __hu_bs_mode=${3:-bash} __hu_bs_key=$2 __hu_bs_mkey="" __hu_bs_both=0 __hu_bs_out __hu_bs_st __hu_bs_i __hu_bs_t0 __hu_bs_s0 __hu_bs_ms=unknown __hu_bs_rr __hu_bs_left __hu_bs_sh
  local -a __hu_bs_jqa=() __hu_bs_jto=()
  HOOK_BPS_FAIL=""
  HOOK_BPS_TEXT_AS=""
  HOOK_BPS_TEXT_EDITS=""
  if { [[ "$__hu_bs_mode" == bash ]] && [[ "$2" =~ $HOOK_BPS_BASH_WORDS_RE ]]; } ||
    { [[ "$__hu_bs_mode" != bash ]] && [[ "$2" =~ $HOOK_BPS_WORDS_RE ]]; } ||
    { [[ "$2" =~ $HOOK_BPS_VALUE_RE && "$2" =~ $HOOK_BPS_ASSIGN_RE ]]; }; then
    __hu_bs_mkey=$__hu_bs_mode
    __hu_bs_both=1
  fi
  if ((HOOK_BPS_MEMO)); then
    for ((__hu_bs_i = 0; __hu_bs_i < ${#HOOK_BPS_MEMO_KEY[@]}; __hu_bs_i++)); do
      if [[ "${HOOK_BPS_MEMO_KEY[__hu_bs_i]}" == "$__hu_bs_key" && "${HOOK_BPS_MEMO_MODE[__hu_bs_i]-}" == "$__hu_bs_mkey" ]]; then
        printf -v "$1" '%s' "${HOOK_BPS_MEMO_VAL[__hu_bs_i]}"
        return 0
      fi
    done
  fi
  hook::_bps_find_shfmt || {
    HOOK_BPS_FAIL="shfmt is not on PATH"
    hook::_bps_install_note
    return 1
  }
  hash jq 2>/dev/null || {
    HOOK_BPS_FAIL="jq is not on PATH"
    return 1
  }
  [[ -n "$HOOK_BPS_JQ" ]] || {
    HOOK_BPS_FAIL="hook-bash-parse.jq is missing beside hook-bash-parse.sh; install the plugin again"
    return 1
  }
  ((! __hu_bs_both)) || [[ -r "$_HOOK_BASH_PARSE_DIR/hook-bash-parse-zsh.jq" ]] || {
    HOOK_BPS_FAIL="hook-bash-parse-zsh.jq is missing beside hook-bash-parse.sh; install the plugin again"
    return 1
  }
  __hu_bs_t0=${EPOCHREALTIME:-}
  __hu_bs_s0=$SECONDS
  __hu_bs_out=$(
    set -o pipefail
    if ((__hu_bs_both)); then
      cd "$_HOOK_BASH_PARSE_DIR" || exit 1
      export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
      declare -F jq >/dev/null 2>&1 || ! command -v timeout >/dev/null 2>&1 || __hu_bs_jto=(timeout "${HOOK_BPS_TIMEOUT:-5}")
      __hu_bs_jqa=(-j -L . --arg mode "$__hu_bs_mode" --argjson marks '{}' "$HOOK_BPS_BOTH_JQ")
    else
      __hu_bs_jqa=(-j "$HOOK_BPS_JQ")
    fi
    {
      printf '%s' "$2" | {
        shfmt -ln bash --to-json <&0 2>/dev/null >&3 &
        printf '%s\n' "$!"
        wait "$!"
        printf '%s\n' "$?"
      } 2>/dev/null | {
        read -r __hu_bs_p
        read -r -t "${HOOK_BPS_TIMEOUT:-5}" __hu_bs_rc && exit "$__hu_bs_rc"
        __hu_bs_rr=$?
        kill "$__hu_bs_p" 2>/dev/null
        ((__hu_bs_rr > 128)) && exit 142
        exit 254
      }
    } 3>&1 | ${__hu_bs_jto[@]+"${__hu_bs_jto[@]}"} jq "${__hu_bs_jqa[@]}" 2>/dev/null
  ) || {
    __hu_bs_st=$?
    if [[ -n "$__hu_bs_t0" && -n "${EPOCHREALTIME:-}" ]]; then
      __hu_bs_ms=$(((10#${EPOCHREALTIME//[!0-9]/} - 10#${__hu_bs_t0//[!0-9]/}) / 1000))
    fi
    if ((__hu_bs_st == 142)); then
      HOOK_BPS_FAIL="shfmt ran past ${HOOK_BPS_TIMEOUT:-5} s (status 142 after $__hu_bs_ms ms)"
    elif ((__hu_bs_st == 124)); then
      HOOK_BPS_FAIL="jq ran past ${HOOK_BPS_TIMEOUT:-5} s (status 124 after $__hu_bs_ms ms)"
    elif ((__hu_bs_st == 254)); then
      HOOK_BPS_FAIL="shfmt's exit status never reached its reader, which hit end of input after $__hu_bs_ms ms, inside the ${HOOK_BPS_TIMEOUT:-5} s bound (status 254)"
    elif ((__hu_bs_st > 128)); then
      HOOK_BPS_FAIL="shfmt or jq ended on signal $((__hu_bs_st - 128)) after $__hu_bs_ms ms, not on the ${HOOK_BPS_TIMEOUT:-5} s bound (status $__hu_bs_st)"
    else
      local -a __hu_bs_to=()
      HOOK_BPS_ZSH_WHY=""
      if ((__hu_bs_st == 1)) && [[ "$__hu_bs_mode" != bash || "$2" == "$HOOK_BPS_ZSH_FOR" || "$2" == *[0-9].* ]]; then
        if [[ "$__hu_bs_mode" == bash && "$2" == *[0-9].* ]]; then
          hook::_bps_zsh_to "$1" "$2" "$__hu_bs_t0" "$__hu_bs_s0" decimals && return 0
        fi
        if [[ "$__hu_bs_mode" != bash || "$2" == "$HOOK_BPS_ZSH_FOR" ]]; then
          hook::_bps_zsh_to "$1" "$2" "$__hu_bs_t0" "$__hu_bs_s0" "$__hu_bs_mode" && return 0
        fi
      fi
      if ! hook::_bps_budget_left __hu_bs_left "$__hu_bs_t0" "$__hu_bs_s0"; then
        HOOK_BPS_FAIL="shfmt rejected it but the parse used the whole ${HOOK_BPS_TIMEOUT:-5} s bound, leaving no time to read why (status $__hu_bs_st after $__hu_bs_ms ms)"
        return 1
      fi
      __hu_bs_sh=$(hash -t shfmt 2>/dev/null) || __hu_bs_sh=shfmt
      command -v timeout >/dev/null 2>&1 && __hu_bs_to=(timeout "$__hu_bs_left")
      __hu_bs_out=$(printf '%s' "$2" | ${__hu_bs_to[@]+"${__hu_bs_to[@]}"} "$__hu_bs_sh" -ln bash 2>&1 >/dev/null)
      __hu_bs_rr=$?
      __hu_bs_out=${__hu_bs_out%%$'\n'*}
      if ((__hu_bs_rr == 124)); then
        HOOK_BPS_FAIL="shfmt's bash re-read ran past ${HOOK_BPS_TIMEOUT:-5} s, the bound it shares with the parse (status 124)"
      elif [[ -n "$__hu_bs_out" ]]; then
        HOOK_BPS_FAIL="shfmt rejects it as bash: $__hu_bs_out"
        if [[ -n "$HOOK_BPS_ZSH_WHY" ]]; then
          hook::_bps_zsh_why
          return 1
        fi
        hook::_bps_syntax_hint "$2" "$__hu_bs_out" || {
          hook::_bps_budget_left __hu_bs_left "$__hu_bs_t0" "$__hu_bs_s0" && {
            ((${#__hu_bs_to[@]} == 0)) || __hu_bs_to=(timeout "$__hu_bs_left")
            printf '%s' "$2" | ${__hu_bs_to[@]+"${__hu_bs_to[@]}"} "$__hu_bs_sh" -ln zsh >/dev/null 2>&1
          } && hook::_bps_zsh_hint "$2"
        }
      else
        HOOK_BPS_FAIL="shfmt or jq failed (status $__hu_bs_st after $__hu_bs_ms ms)"
      fi
    fi
    return 1
  }
  __hu_bs_out=${__hu_bs_out%$'\r'}
  if ((HOOK_BPS_MEMO)); then
    HOOK_BPS_MEMO_KEY+=("$__hu_bs_key")
    HOOK_BPS_MEMO_MODE+=("$__hu_bs_mkey")
    HOOK_BPS_MEMO_VAL+=("$__hu_bs_out")
  fi
  printf -v "$1" '%s' "$__hu_bs_out"
}

hook::_bps_budget_left() {
  local __hu_bl_ms
  if [[ -n "$2" && -n "${EPOCHREALTIME:-}" ]]; then
    __hu_bl_ms=$((${HOOK_BPS_TIMEOUT:-5} * 1000 - (10#${EPOCHREALTIME//[!0-9]/} - 10#${2//[!0-9]/}) / 1000))
  else
    __hu_bl_ms=$(((${HOOK_BPS_TIMEOUT:-5} - (SECONDS - $3)) * 1000))
  fi
  ((__hu_bl_ms > 0)) || return 1
  printf -v "$1" '%d.%03d' $((__hu_bl_ms / 1000)) $((__hu_bl_ms % 1000))
}

hook::_bps_syntax_hint() {
  local LC_ALL=C __hu_sh_l __hu_sh_c __hu_sh_i __hu_sh_n __hu_sh_pre __hu_sh_cmd=''
  local __hu_sh_find='(^|[[:space:];&|(])find[[:space:]][^;&|)]*$' __hu_sh_tok="^([^\\'\"]*)(\\\\.|'[^']*'|\"([^\"\\]|\\\\.)*\")"
  local -a __hu_sh_ln=()
  case "$2" in
    *'encountered `(`'*)
      [[ "$2" =~ ^[^:]*:([0-9]+):([0-9]+): ]] || return 1
      __hu_sh_l=${BASH_REMATCH[1]} __hu_sh_c=${BASH_REMATCH[2]}
      mapfile -t -n "$__hu_sh_l" __hu_sh_ln <<<"$1"
      __hu_sh_i=$((__hu_sh_l - 1))
      __hu_sh_ln[__hu_sh_i]=${__hu_sh_ln[__hu_sh_i]:0:__hu_sh_c-1}
      __hu_sh_n=${#__hu_sh_ln[__hu_sh_i]}
      while ((__hu_sh_i > 0 && __hu_sh_n <= 2048)) && [[ "${__hu_sh_ln[__hu_sh_i - 1]}" == *\\ ]]; do
        __hu_sh_i=$((__hu_sh_i - 1))
        __hu_sh_n=$((__hu_sh_n + ${#__hu_sh_ln[__hu_sh_i]} + 1))
      done
      ((__hu_sh_n <= 2048)) || return 1
      printf -v __hu_sh_pre '%s\n' "${__hu_sh_ln[@]:__hu_sh_i}"
      while [[ "$__hu_sh_pre" =~ $__hu_sh_tok ]]; do
        __hu_sh_cmd+="${BASH_REMATCH[1]}x"
        __hu_sh_pre=${__hu_sh_pre:${#BASH_REMATCH[0]}}
      done
      __hu_sh_cmd+=${__hu_sh_pre%$'\n'}
      __hu_sh_cmd=${__hu_sh_cmd##*$'\n'}
      __hu_sh_cmd=${__hu_sh_cmd//[<>]&/ }
      __hu_sh_cmd=${__hu_sh_cmd//&>/ }
      [[ "$__hu_sh_cmd" =~ $__hu_sh_find ]] || return 1
      HOOK_BPS_FAIL+="; escape find's grouping parentheses as \( and \)"
      ;;
    *'without closing quote'*)
      HOOK_BPS_FAIL+="; the usual cause is an apostrophe inside single quotes (write it as '\\'') or a backtick inside double quotes (use single quotes for patterns)"
      ;;
    *) return 1 ;;
  esac
}

hook::_bps_zsh_hint() {
  local __hu_zh="a zsh-only construct: write it in bash syntax"
  local __hu_split='[$][{]=[A-Za-z_]' __hu_flags='[$][{][(][^)]*[)]' __hu_sw='[$][{][~^][A-Za-z_]'
  local __hu_tmp='(^|[[:space:];&|(])=[(]' __hu_qual='[]*?][(][^)]*[)]' __hu_loop='(^|[[:space:];&|])(foreach|repeat)[[:space:]]'
  if [[ "$1" =~ $__hu_split ]]; then
    __hu_zh='${=NAME}, zsh word splitting: in bash, split with read -ra ARR <<<"$NAME" and loop over "${ARR[@]}"'
  elif [[ "$1" =~ $__hu_flags ]]; then
    __hu_zh='${(flags)NAME}, zsh parameter flags: in bash, use mapfile -t, read -ra or ${NAME//from/to}'
  elif [[ "$1" =~ $__hu_sw ]]; then
    __hu_zh='${^NAME} or ${~NAME}, zsh expansion switches: in bash, loop over an array or glob the pattern unquoted'
  elif [[ "$1" =~ $__hu_tmp ]]; then
    __hu_zh='=(command), zsh temp-file substitution: in bash, use <(command) or a mktemp file'
  elif [[ "$1" =~ $__hu_qual ]]; then
    __hu_zh='a zsh glob qualifier such as *(.) or *(N): in bash, use find, or shopt -s nullglob before the glob'
  elif [[ "$1" =~ $__hu_loop ]]; then
    __hu_zh="${BASH_REMATCH[2]}, a zsh loop: in bash, use for or while"
  fi
  HOOK_BPS_FAIL+="; it parses as zsh, which the Bash tool may run, but the guards read bash only. It uses $__hu_zh"
}

HOOK_BPS_INSTALL_NOTE='.local/state/claude-guardrails/shfmt-install-failed'

hook::_bps_install_note() {
  local __hu_bn_l=""
  [[ -r "${HOME:-}/$HOOK_BPS_INSTALL_NOTE" ]] || return 0
  IFS= read -r __hu_bn_l <"$HOME/$HOOK_BPS_INSTALL_NOTE" || [[ -n "$__hu_bn_l" ]]
  [[ -n "$__hu_bn_l" ]] && HOOK_BPS_FAIL+="; the session's shfmt install failed: $__hu_bn_l"
  return 0
}

hook::_bps_refuse() {
  ((${HOOK_BPS_FAIL_OPEN:-0})) && exit 0
  local __hu_br_m="BLOCKED: the guard reads a command through shfmt and got no parse (${HOOK_BPS_FAIL:-no reason recorded}), so it cannot check this call. Fix the syntax, or install shfmt and jq, then reissue the call."
  local __hu_br_k=shfmt-unparsable __hu_br_x __hu_br_s=${HOOK_BPS_SPAN:-}
  if [[ -n "${__hu_bspan:-}" ]]; then
    if [[ -n "$__hu_br_s" ]]; then
      __hu_br_s+=", read again as $__hu_bspan"
    else
      __hu_br_s="hook-utils: $__hu_bspan"
    fi
  fi
  if [[ -n "$__hu_br_s" ]]; then
    __hu_br_x=${__hu_bcmd:0:256}
    __hu_br_x=${__hu_br_x//$'\n'/ }
    __hu_br_x=${__hu_br_x//[[:cntrl:]]/}
    ((${#__hu_br_x} > 60)) && __hu_br_x="${__hu_br_x:0:60}..."
    __hu_br_m="BLOCKED: the guard reads text it lifted from the command through shfmt and got no parse (${HOOK_BPS_FAIL:-no reason recorded}), so it cannot check this call. Lifted text: $__hu_br_s. A line:col in that reason counts from the start of that text, not of the command; the text begins: \"$__hu_br_x\". Fix the syntax there, or install shfmt and jq, then reissue the call."
    __hu_br_k=shfmt-unparsable-span
  fi
  if declare -F guard::say_once >/dev/null; then
    guard::say_once "$__hu_br_k" "$__hu_br_m"
  else
    printf '%s\n' "$__hu_br_m" >&2
  fi
  exit 2
}

hook::_bps_tree_word() {
  local __hu_bn __hu_bv __hu_btag __hu_bansi
  __hu_bq=${__hu_bt[__hu_bi++]}
  __hu_bn=${__hu_bt[__hu_bi++]}
  __hu_bw=""
  __hu_bexp=0
  __hu_bbare=0
  while ((__hu_bn-- > 0)); do
    __hu_btag=${__hu_bt[__hu_bi++]}
    __hu_bv=${__hu_bt[__hu_bi++]}
    case "$__hu_btag" in
      L) __hu_bw+=$__hu_bv ;;
      A)
        hook::ansi_c_decode_to __hu_bansi "$__hu_bv"
        __hu_bw+=$__hu_bansi
        ;;
      Q)
        __hu_bexp=1
        __hu_bw+=${__hu_bcmd:${__hu_bv%:*}:$((${__hu_bv#*:} - ${__hu_bv%:*}))}
        ;;
      *)
        __hu_bexp=1
        __hu_bbare=1
        __hu_bw+=${__hu_bcmd:${__hu_bv%:*}:$((${__hu_bv#*:} - ${__hu_bv%:*}))}
        ;;
    esac
  done
}

hook::_bps_tree_decode() {
  local __hu_bi=0 __hu_bo __hu_bq __hu_bw __hu_bexp __hu_bbare __hu_bk __hu_bn=${#__hu_bt[@]} __hu_br __hu_bj __hu_bs __hu_bl __hu_bd __hu_be __hu_bc __hu_bp __hu_bps __hu_bnl __hu_bstrip __hu_bquoted __hu_bsub __hu_bempty __hu_bfirst __hu_bwin
  local __hu_bcn=${#__hu_bcmd}
  __hu_bp=0 __hu_bps=0
  __hu_bx=$__hu_bn
  while ((__hu_bi < __hu_bn)); do
    case "${__hu_bt[__hu_bi++]}" in
      X)
        __hu_bx=$__hu_bi
        return 0
        ;;
      G)
        __hu_bk=${__hu_bt[__hu_bi++]}
        __hu_br=${__hu_bt[__hu_bi++]}
        __hu_ac+=("$__hu_bk")
        __hu_rc+=("$__hu_br")
        for ((__hu_bj = 0; __hu_bj < __hu_bk; __hu_bj++)); do
          hook::_bps_tree_word
          __hu_wd+=("$__hu_bw")
          __hu_wq+=("$__hu_bq")
          __hu_we+=("$__hu_bexp")
          __hu_wb+=("$__hu_bbare")
        done
        for ((__hu_bj = 0; __hu_bj < __hu_br; __hu_bj++)); do
          __hu_rop+=("${__hu_bt[__hu_bi++]}")
          __hu_rfd+=("${__hu_bt[__hu_bi++]}")
          __hu_bs=${__hu_bt[__hu_bi++]}
          __hu_ro+=("${__hu_bt[__hu_bi++]}")
          hook::_bps_tree_word
          __hu_rtg+=("$__hu_bw")
          ((__hu_bs)) && __hu_bs=1
          __hu_rq+=("$__hu_bs")
        done
        ;;
      H)
        __hu_bs=${__hu_bt[__hu_bi++]}
        __hu_bo=${__hu_bt[__hu_bi++]}
        __hu_bquoted=${__hu_bt[__hu_bi++]}
        __hu_bstrip=${__hu_bt[__hu_bi++]}
        __hu_bd=${__hu_bt[__hu_bi++]}
        __hu_bsub=${__hu_bt[__hu_bi++]}
        if ((${__hu_bt[__hu_bi++]})); then
          HOOK_BPS_FAIL="a here-doc delimiter with a backslash inside double quotes, which bash and shfmt end on different lines"
          return 1
        fi
        if ((__hu_bsub >= 0)) && [[ "${__hu_bcmd:__hu_bo:__hu_bsub-__hu_bo}" != *$'\n'* ]]; then
          HOOK_BPS_FAIL="a here-doc whose text starts after the substitution that opens it ends, which shells read differently"
          return 1
        fi
        __hu_be=${__hu_bcmd:__hu_bo}
        __hu_be=${__hu_be%%$'\n'*}
        __hu_bnl=$((__hu_bo + ${#__hu_be} + 1))
        if ((${__hu_bt[__hu_bi++]})) ||
          ((__hu_bs >= 0 && __hu_bs != __hu_bnl && (__hu_bs != __hu_bp || __hu_bps < __hu_bnl))); then
          HOOK_BPS_FAIL="a here-doc whose text bash and shfmt may start on different lines"
          return 1
        fi
        __hu_bempty=0
        if ((__hu_bs < 0)); then
          __hu_bempty=1
          __hu_bs=$__hu_bnl
          ((__hu_bp > __hu_bs)) && __hu_bs=$__hu_bp
        fi
        __hu_be=$__hu_bs
        __hu_bc=0
        __hu_bfirst=1
        __hu_bwin=""
        while ((__hu_be < __hu_bcn)); do
          if [[ "$__hu_bwin" != *$'\n'* ]]; then
            __hu_bwin=${__hu_bcmd:__hu_be:4096}
            [[ "$__hu_bwin" == *$'\n'* ]] || __hu_bwin=${__hu_bcmd:__hu_be}
          fi
          __hu_bl=${__hu_bwin%%$'\n'*}
          __hu_bwin=${__hu_bwin:${#__hu_bl}+1}
          ((${#__hu_bwin} > 4096)) && __hu_bwin=""
          __hu_be=$((__hu_be + ${#__hu_bl} + 1))
          if ((__hu_bstrip)); then
            while [[ "$__hu_bl" == $'\t'* ]]; do __hu_bl=${__hu_bl#?}; done
          fi
          if [[ "$__hu_bl" == "$__hu_bd" ]]; then
            __hu_bc=1
            break
          fi
          __hu_bfirst=0
        done
        if ((! __hu_bc)); then
          HOOK_BPS_FAIL="a here-doc with no closing delimiter line, so bash and the guards may disagree on where its text ends"
          return 1
        fi
        if ((__hu_bempty && ! __hu_bfirst)); then
          HOOK_BPS_FAIL="a here-doc shfmt reads as empty whose closing line comes later, so bash and the guards may disagree on where its text ends"
          return 1
        fi
        ((__hu_be > __hu_bcn)) && __hu_be=$__hu_bcn
        __hu_bps=$__hu_bs
        __hu_bp=$__hu_be
        __hu_hs+=("$__hu_bs")
        __hu_hb+=("$__hu_bs $__hu_be $__hu_bquoted $__hu_bc $__hu_bd")
        if ((! __hu_bquoted)); then
          __hu_bl=${__hu_bcmd:__hu_bs:__hu_be-__hu_bs}
          if [[ "$__hu_bl" == *$'\\\n'* ]]; then
            ((__hu_bstrip)) && __hu_bq='<<-' || __hu_bq='<<'
            __hu_bt_more+=(": $__hu_bq$__hu_bd"$'\n'"${__hu_bl//$'\\\n'/}")
          fi
        fi
        ;;
      B)
        HOOK_BPS_BACKQUOTES=$((${HOOK_BPS_BACKQUOTES:-0} + 1))
        __hu_bs=${__hu_bt[__hu_bi++]}
        __hu_be=${__hu_bt[__hu_bi++]}
        __hu_bc=${__hu_bt[__hu_bi++]}
        if ((__hu_bc)); then
          HOOK_BPS_FAIL="a here-doc opened inside backticks, which bash reads differently"
          return 1
        fi
        for __hu_bj in ${__hu_hs[@]+"${__hu_hs[@]}"}; do
          if ((__hu_bj > __hu_bs && __hu_bj < __hu_be)); then
            HOOK_BPS_FAIL="a here-doc body that starts inside backticks, which bash reads differently"
            return 1
          fi
        done
        __hu_bl=${__hu_bcmd:__hu_bs+1:__hu_be-__hu_bs-2}
        __hu_bd=${__hu_bl//\\\\/}
        __hu_bd=${__hu_bd//\\\`/}
        if [[ "$__hu_bd" == *\`* ]]; then
          HOOK_BPS_FAIL="backticks bash would end at a different backtick"
          return 1
        fi
        if [[ "$__hu_bl" == *\\\`* ]]; then
          __hu_bl=${__hu_bl//\\\\/$'\x01'}
          __hu_bl=${__hu_bl//\\\`/\`}
          __hu_bl=${__hu_bl//\\\$/\$}
          __hu_bt_more+=("${__hu_bl//$'\x01'/\\}")
        fi
        ;;
      E) __hu_bext=1 ;;
      Y)
        __hu_bs=${__hu_bt[__hu_bi++]}
        if [[ "${__hu_bcmd:__hu_bs:1}" == '#' ]]; then
          __hu_sp=${__hu_sp:-$__hu_bcmd}
          __hu_sp=${__hu_sp:0:__hu_bs+__hu_bsshift}';_'${__hu_sp:__hu_bs+__hu_bsshift+1}
          __hu_spins+=($((__hu_bs + __hu_bsshift)))
          ((__hu_bsshift += 1))
        fi
        ;;
      *)
        HOOK_BPS_FAIL="a parse tree entry the reader does not know"
        return 1
        ;;
    esac
  done
}

hook::_bps_words_decode() {
  local __hu_bi=$1 __hu_bk __hu_bs __hu_bc __hu_bq __hu_bw __hu_bexp __hu_bbare __hu_bn=${#__hu_bt[@]}
  while ((__hu_bi < __hu_bn)); do
    __hu_bk=${__hu_bt[__hu_bi++]}
    __hu_bs=${__hu_bt[__hu_bi++]}
    case "$__hu_bk" in
      W)
        __hu_xs+=("$__hu_bs")
        __hu_bc=${__hu_bt[__hu_bi++]}
        __hu_xc+=("$__hu_bc")
        for (( ; __hu_bc > 0; __hu_bc--)); do
          hook::_bps_tree_word
          __hu_xw+=("$__hu_bw")
          __hu_xq+=("$__hu_bq")
          __hu_xe+=("$__hu_bexp")
          __hu_xb+=("$__hu_bbare")
        done
        ;;
      T)
        __hu_btexts+=("${__hu_bt[__hu_bi]}" "${__hu_bt[__hu_bi + 1]}")
        __hu_bi=$((__hu_bi + 2))
        ;;
      *)
        case "${__hu_bt[__hu_bi]}" in
          'too many '* | 'a command past '* | 'nested function '*)
            HOOK_BPS_FAIL="the word reader hit its limit (${__hu_bt[__hu_bi]}). Split the command, or run the work from a script file"
            ;;
          *)
            HOOK_BPS_FAIL="a word that zsh splits or rewrites stands where the shell reads ${__hu_bt[__hu_bi]}, and the command does not show its text. Write that word out, or put -- before it"
            ;;
        esac
        return 1
        ;;
    esac
  done
}

hook::_bps_give_up() {
  ((__hu_bsoft)) && return 1
  hook::_bps_refuse
}

hook::_bps_hd_known() {
  local __hu_ke __hu_kh __hu_ks __hu_kn __hu_ki __hu_kc __hu_kf
  for __hu_ke in ${HOOK_HEREDOC_BODIES[@]+"${HOOK_HEREDOC_BODIES[@]}"}; do
    __hu_ks=${__hu_ke%% *}
    __hu_ke=${__hu_ke#* }
    __hu_kn=${__hu_ke%% *}
    __hu_kc=0
    for __hu_ki in "$@"; do ((__hu_ki < __hu_ks)) && __hu_kc=$((__hu_kc + 1)); done
    __hu_ks=$((__hu_ks - __hu_kc))
    __hu_kc=0
    for __hu_ki in "$@"; do ((__hu_ki < __hu_kn)) && __hu_kc=$((__hu_kc + 1)); done
    __hu_kn=$((__hu_kn - __hu_kc))
    __hu_kf=0
    for __hu_kh in ${__hu_hb[@]+"${__hu_hb[@]}"}; do
      [[ "$__hu_kh" == "$__hu_ks $__hu_kn "* ]] && {
        __hu_kf=1
        break
      }
    done
    ((__hu_kf)) || return 1
  done
}

hook::_bps_hd_check() {
  local __hu_km=$1
  shift
  case "$__hu_km" in
    none) ((${#HOOK_HEREDOC_BODIES[@]} == 0)) && return 0 ;;
    joined) ((${#HOOK_HEREDOC_BODIES[@]} <= 1)) && return 0 ;;
    *) hook::_bps_hd_known "$@" && return 0 ;;
  esac
  HOOK_BPS_FAIL="a here-doc only a second reading of the command sees"
  hook::_bps_give_up
}

hook::_bps_clear_segment() {
  HOOK_SEG_EXTRA=0
  HOOK_SEG_WORD_QUOTED=()
  HOOK_SEG_WORD_EXPANDS=()
  HOOK_SEG_WORD_BARE_EXP=()
  HOOK_SEG_REDIR_OP=()
  HOOK_SEG_REDIR_FD=()
  HOOK_SEG_REDIR_TARGET=()
  HOOK_SEG_REDIR_QUOTED=()
  HOOK_SEG_REDIR_OPAQUE=()
}

hook::_bps_read_as() {
  __hu_bcmd=$HOOK_BPS_TEXT_AS
  __hu_bedits=$HOOK_BPS_TEXT_EDITS
  if ((__hu_bz)); then
    HOOK_BPS_ZSH_AS=$__hu_bcmd
    HOOK_BPS_ZSH_OUT=$__hu_bout
    HOOK_BPS_ZSH_EDITS=$HOOK_BPS_TEXT_EDITS
  fi
}

hook::_bps_unmap_pos() {
  local -i __hu_up_p=$2 __hu_up_sh=0 __hu_up_j __hu_up_s __hu_up_e __hu_up_n=${#__hu_uh_es[@]}
  for ((__hu_up_j = __hu_up_n - 1; __hu_up_j >= 0; __hu_up_j--)); do
    __hu_up_s=$((__hu_uh_es[__hu_up_j] + __hu_up_sh))
    ((__hu_up_p <= __hu_up_s)) && break
    __hu_up_e=${__hu_uh_ee[__hu_up_j]}
    __hu_up_sh=$((__hu_up_sh + __hu_uh_el[__hu_up_j] - (__hu_up_e - __hu_uh_es[__hu_up_j])))
  done
  printf -v "$1" '%d' $((__hu_up_p - __hu_up_sh))
}

hook::_bps_unmap_heredocs() {
  local __hu_uh_s __hu_uh_e __hu_uh_i __hu_uh_row __hu_uh_b __hu_uh_u __hu_uh_rest
  local -a __hu_uh_es=() __hu_uh_ee=() __hu_uh_el=()
  local -i __hu_uh_idx
  while IFS=' ' read -r __hu_uh_s __hu_uh_e __hu_uh_i; do
    [[ -n "$__hu_uh_s" && -n "$__hu_uh_e" ]] || continue
    __hu_uh_es+=("$__hu_uh_s")
    __hu_uh_ee+=("$__hu_uh_e")
    __hu_uh_el+=("${#__hu_uh_i}")
  done <<<"$1"
  ((${#__hu_uh_es[@]})) || return 0
  for __hu_uh_idx in "${!HOOK_HEREDOC_BODIES[@]}"; do
    __hu_uh_row=${HOOK_HEREDOC_BODIES[__hu_uh_idx]}
    __hu_uh_b=${__hu_uh_row%% *}
    __hu_uh_rest=${__hu_uh_row#* }
    __hu_uh_u=${__hu_uh_rest%% *}
    __hu_uh_rest=${__hu_uh_rest#* }
    hook::_bps_unmap_pos __hu_uh_b "$__hu_uh_b"
    hook::_bps_unmap_pos __hu_uh_u "$__hu_uh_u"
    HOOK_HEREDOC_BODIES[__hu_uh_idx]="$__hu_uh_b $__hu_uh_u $__hu_uh_rest"
  done
}

hook::_bps_trap_segment() {
  if [[ "$*" == *'$'* && "${1##*/}" == @(rm|rmdir|unlink|trash) ]]; then
    local __hu_ts_i __hu_ts_end=0 __hu_ts_keep=0 __hu_ts_a
    local -a __hu_ts_w=("$1") __hu_ts_q=("${HOOK_SEG_WORD_QUOTED[0]:-0}") __hu_ts_e=("${HOOK_SEG_WORD_EXPANDS[0]:-0}") __hu_ts_b=("${HOOK_SEG_WORD_BARE_EXP[0]:-0}")
    for ((__hu_ts_i = 2; __hu_ts_i <= $#; __hu_ts_i++)); do
      __hu_ts_a="${!__hu_ts_i}"
      if ((! __hu_ts_end)) && [[ "$__hu_ts_a" == -- ]]; then
        __hu_ts_end=1
        __hu_ts_w+=("$__hu_ts_a")
        __hu_ts_q+=("${HOOK_SEG_WORD_QUOTED[__hu_ts_i - 1]:-0}")
        __hu_ts_e+=("${HOOK_SEG_WORD_EXPANDS[__hu_ts_i - 1]:-0}")
        __hu_ts_b+=("${HOOK_SEG_WORD_BARE_EXP[__hu_ts_i - 1]:-0}")
      elif ((! __hu_ts_end)) && [[ "$__hu_ts_a" == -* ]]; then
        __hu_ts_w+=("$__hu_ts_a")
        __hu_ts_q+=("${HOOK_SEG_WORD_QUOTED[__hu_ts_i - 1]:-0}")
        __hu_ts_e+=("${HOOK_SEG_WORD_EXPANDS[__hu_ts_i - 1]:-0}")
        __hu_ts_b+=("${HOOK_SEG_WORD_BARE_EXP[__hu_ts_i - 1]:-0}")
      elif [[ "$__hu_ts_a" != *'$'* || "$__hu_ts_a" == /* || "$__hu_ts_a" == '~'* || "$__hu_ts_a" == *..* ]] ||
        [[ "${__hu_ts_a,,}" =~ (^|[^a-z0-9_])\$(\{)?(home|pwd|oldpwd|userprofile|systemroot|windir|root)([^a-z0-9_]|$) ]]; then
        __hu_ts_keep=1
        __hu_ts_w+=("$__hu_ts_a")
        __hu_ts_q+=("${HOOK_SEG_WORD_QUOTED[__hu_ts_i - 1]:-0}")
        __hu_ts_e+=("${HOOK_SEG_WORD_EXPANDS[__hu_ts_i - 1]:-0}")
        __hu_ts_b+=("${HOOK_SEG_WORD_BARE_EXP[__hu_ts_i - 1]:-0}")
      fi
    done
    ((__hu_ts_keep)) || return 0
    HOOK_SEG_WORD_QUOTED=("${__hu_ts_q[@]}")
    HOOK_SEG_WORD_EXPANDS=("${__hu_ts_e[@]}")
    HOOK_SEG_WORD_BARE_EXP=("${__hu_ts_b[@]}")
    "$__hu_btrap_cb" "${__hu_ts_w[@]}"
    return
  fi
  "$__hu_btrap_cb" "$@"
}

# shellcheck disable=SC2034 # false-positive: HOOK_SEG_* are read by the callback's caller
hook::bash_parse_segments_shfmt() {
  local __hu_bcmd=$1 __hu_bcb=$2 __hu_bsoft=${3:-0} __hu_bspan=${4:-} __hu_bout=""
  local __hu_sp="" __hu_bsshift=0 __hu_bext=0
  local -a __hu_spins=()
  if [[ -z "${__hu_bps_in:-}" ]]; then
    local __hu_bps_in=1
    HOOK_BPS_PARSES=0
    HOOK_BPS_BACKQUOTES=0
  fi
  HOOK_BPS_PARSES=$((${HOOK_BPS_PARSES:-0} + 1))
  if ((HOOK_BPS_PARSES > HOOK_BPS_MAX_PARSES)); then
    HOOK_BPS_FAIL="more than $HOOK_BPS_MAX_PARSES parses for one command (nested second readings)"
    hook::_bps_give_up || return 1
  fi
  local -a __hu_bt=() __hu_ac=() __hu_rc=() __hu_wd=() __hu_wq=() __hu_we=() __hu_wb=() __hu_rop=() __hu_rfd=() __hu_rtg=() __hu_rq=() __hu_ro=() __hu_hb=() __hu_hs=() __hu_bt_more=()
  local -a __hu_btexts=()
  local -a __hu_xs=() __hu_xc=() __hu_xw=() __hu_xq=() __hu_xe=() __hu_xb=()
  local __hu_bmode=${5:-} __hu_bz=0 __hu_bx=0 __hu_xi=0 __hu_xo=0 __hu_bt0=${EPOCHREALTIME:-} __hu_bs0=$SECONDS __hu_bedits=""
  [[ -n "$HOOK_BPS_ZSH_FOR" && "$__hu_bcmd" == "$HOOK_BPS_ZSH_FOR" ]] && __hu_bz=1
  [[ -n "$__hu_bmode" ]] || hook::_bps_mode_to __hu_bmode "$__hu_bcmd"
  if ((__hu_bz)) && [[ -n "$HOOK_BPS_ZSH_AS" ]]; then
    __hu_bout=$HOOK_BPS_ZSH_OUT
    __hu_bcmd=$HOOK_BPS_ZSH_AS
    __hu_bedits=$HOOK_BPS_ZSH_EDITS
  else
    hook::_bps_shfmt_to __hu_bout "$__hu_bcmd" "$__hu_bmode" || hook::_bps_give_up || return 1
    if [[ -n "$HOOK_BPS_TEXT_AS" ]]; then
      hook::_bps_read_as
    elif [[ "$__hu_bmode" != bash && "$__hu_bcmd" =~ $HOOK_BPS_BARE_RE ]]; then
      if hook::_bps_zsh_to __hu_bout "$__hu_bcmd" "$__hu_bt0" "$__hu_bs0" "$__hu_bmode"; then
        hook::_bps_read_as
      else
        [[ -n "$HOOK_BPS_FAIL" ]] || HOOK_BPS_FAIL="a zsh expansion the guards do not read"
        [[ -z "$HOOK_BPS_ZSH_WHY" ]] || hook::_bps_zsh_why
        hook::_bps_give_up || return 1
      fi
    fi
  fi
  eval "__hu_bt=($__hu_bout)"
  hook::_c_locale hook::_bps_tree_decode || hook::_bps_give_up || return 1
  if ((__hu_bext)); then
    HOOK_BPS_FAIL="an extglob pattern, which shfmt and bash do not read the same way"
    HOOK_BPS_ZSH_WHY=""
    if { ((__hu_bz)) || [[ "$__hu_bmode" != bash ]]; } && hook::_bps_zsh_to __hu_bout "$__hu_bcmd" "$__hu_bt0" "$__hu_bs0" "$__hu_bmode"; then
      hook::_bps_read_as
      __hu_bt=() __hu_ac=() __hu_rc=() __hu_wd=() __hu_wq=() __hu_we=() __hu_wb=() __hu_rop=() __hu_rfd=() __hu_rtg=() __hu_rq=() __hu_ro=() __hu_hb=() __hu_hs=() __hu_bt_more=()
      __hu_sp="" __hu_bsshift=0 __hu_spins=()
      eval "__hu_bt=($__hu_bout)"
      hook::_c_locale hook::_bps_tree_decode || hook::_bps_give_up || return 1
    else
      [[ -z "$HOOK_BPS_ZSH_WHY" ]] || hook::_bps_zsh_why
      hook::_bps_give_up || return 1
    fi
  fi
  hook::_c_locale hook::_bps_words_decode "$__hu_bx" || hook::_bps_give_up || return 1
  local __hu_s __hu_w=0 __hu_r=0 __hu_a __hu_c __hu_x __hu_hm __hu_hl
  local -a __hu_argv=()
  for ((__hu_s = 0; __hu_s < ${#__hu_ac[@]}; __hu_s++)); do
    __hu_a=${__hu_ac[__hu_s]}
    __hu_c=${__hu_rc[__hu_s]}
    __hu_argv=("${__hu_wd[@]:__hu_w:__hu_a}")
    HOOK_SEG_EXTRA=0
    HOOK_SEG_WORD_QUOTED=("${__hu_wq[@]:__hu_w:__hu_a}")
    HOOK_SEG_WORD_EXPANDS=("${__hu_we[@]:__hu_w:__hu_a}")
    HOOK_SEG_WORD_BARE_EXP=("${__hu_wb[@]:__hu_w:__hu_a}")
    HOOK_SEG_REDIR_OP=(${__hu_rop[@]+"${__hu_rop[@]:__hu_r:__hu_c}"})
    HOOK_SEG_REDIR_FD=(${__hu_rfd[@]+"${__hu_rfd[@]:__hu_r:__hu_c}"})
    HOOK_SEG_REDIR_TARGET=(${__hu_rtg[@]+"${__hu_rtg[@]:__hu_r:__hu_c}"})
    HOOK_SEG_REDIR_QUOTED=(${__hu_rq[@]+"${__hu_rq[@]:__hu_r:__hu_c}"})
    HOOK_SEG_REDIR_OPAQUE=(${__hu_ro[@]+"${__hu_ro[@]:__hu_r:__hu_c}"})
    __hu_w=$((__hu_w + __hu_a))
    __hu_r=$((__hu_r + __hu_c))
    "$__hu_bcb" "${__hu_argv[@]}"
    while ((__hu_xi < ${#__hu_xs[@]} && __hu_xs[__hu_xi] == __hu_s)); do
      __hu_a=${__hu_xc[__hu_xi++]}
      hook::_bps_clear_segment
      HOOK_SEG_EXTRA=1
      HOOK_SEG_WORD_QUOTED=("${__hu_xq[@]:__hu_xo:__hu_a}")
      HOOK_SEG_WORD_EXPANDS=("${__hu_xe[@]:__hu_xo:__hu_a}")
      HOOK_SEG_WORD_BARE_EXP=("${__hu_xb[@]:__hu_xo:__hu_a}")
      "$__hu_bcb" "${__hu_xw[@]:__hu_xo:__hu_a}"
      __hu_xo=$((__hu_xo + __hu_a))
    done
  done
  hook::_bps_clear_segment
  if [[ -n "$__hu_sp" ]]; then
    HOOK_HEREDOC_BODIES=()
    hook::bash_parse_segments_shfmt "$__hu_sp" "$__hu_bcb" "$__hu_bsoft" "$__hu_bspan" "$__hu_bmode" || return 1
    hook::_bps_hd_check map ${__hu_spins[@]+"${__hu_spins[@]}"} || return 1
  fi
  for __hu_x in ${__hu_bt_more[@]+"${__hu_bt_more[@]}"}; do
    HOOK_HEREDOC_BODIES=()
    __hu_hm=none
    __hu_hl="the text inside backticks, its escaped backticks, dollars and backslashes unescaped"
    if [[ "$__hu_x" == ': <<'* ]]; then
      __hu_hm=joined
      __hu_hl="an unquoted here-doc body, its backslash-newlines joined, after a \`: <<DELIMITER\` first line"
    fi
    hook::bash_parse_segments_shfmt "$__hu_x" "$__hu_bcb" "$__hu_bsoft" "$__hu_hl" "$__hu_bmode" || return 1
    hook::_bps_hd_check "$__hu_hm" || return 1
  done
  [[ "$__hu_bcb" == hook::_bps_trap_segment ]] || local __hu_btrap_cb=$__hu_bcb
  for ((__hu_s = 0; __hu_s < ${#__hu_btexts[@]}; __hu_s += 2)); do
    __hu_c=$__hu_bcb
    [[ "${__hu_btexts[__hu_s]}" != trap ]] || __hu_c=hook::_bps_trap_segment
    if ! hook::bash_parse_segments_shfmt "${__hu_btexts[__hu_s + 1]}" "$__hu_c" 1 "the text of a trap, an alias or eval" "$__hu_bmode"; then
      hook::_bps_give_up || return 1
    fi
  done
  HOOK_HEREDOC_BODIES=(${__hu_hb[@]+"${__hu_hb[@]}"})
  [[ -z "$__hu_bedits" || ${#HOOK_HEREDOC_BODIES[@]} -eq 0 ]] || hook::_c_locale hook::_bps_unmap_heredocs "$__hu_bedits"
  return 0
}
