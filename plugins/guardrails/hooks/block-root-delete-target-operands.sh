# shellcheck shell=bash

[[ -n "${_RDT_MOD_OPERANDS_LOADED:-}" ]] && return 0
_RDT_MOD_OPERANDS_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_close_brace_to() {
  local __bc_s="$2" __bc_i __bc_d=1
  for ((__bc_i = 0; __bc_i < ${#__bc_s}; __bc_i++)); do
    case "${__bc_s:__bc_i:1}" in
      '$')
        if [[ "${__bc_s:__bc_i+1:1}" == '{' ]]; then
          __bc_d=$((__bc_d + 1))
          __bc_i=$((__bc_i + 1))
        fi
        ;;
      '}')
        __bc_d=$((__bc_d - 1))
        if ((__bc_d == 0)); then
          printf -v "$1" '%s' "$__bc_i"
          return 0
        fi
        ;;
      *) ;;
    esac
  done
  return 1
}

rdt_bare_var() {
  local s="$1" safe=1 unit inner i
  local re_plain='^\$([a-z_][a-z0-9_]*|[0-9]|[@*#?$!-])' re_safe='^[a-z_][a-z0-9_]*:\?'
  [[ "$s" == '$'* ]] || return 1
  while [[ -n "$s" ]]; do
    if [[ "$s" == '${'* ]]; then
      rdt_close_brace_to i "${s:2}" || return 0
      unit="${s:0:i+3}"
      inner="${s:2:i}"
      [[ "$inner" =~ $re_safe ]] || safe=0
    elif [[ "$s" =~ $re_plain ]]; then
      unit="${BASH_REMATCH[0]}"
      safe=0
    else
      local rem="$s" re_br='\[[^]]*\]'
      while [[ "$rem" =~ $re_br ]]; do rem="${rem/"${BASH_REMATCH[0]}"/}"; done
      [[ "$rem" == *[[:alnum:]_]* ]] && return 1
      break
    fi
    s="${s:${#unit}}"
  done
  ((safe == 0))
}

rdt_name_set() {
  local n="$1" t="$COMMAND" v grounded=0 self_ref re ref
  local re_ref='\$\{?([A-Za-z_][A-Za-z0-9_]*)'
  RDT_NAME_SET_CALLS=$((RDT_NAME_SET_CALLS + 1))
  ((RDT_NAME_SET_CALLS > RDT_NAME_SET_MAX || $2 > 4)) && return 1
  [[ "$t" =~ $RDT_NAME_SET_FORBID_RE ]] && return 1
  local tq="${t//[\"\'\\]/}" rest seg b w head post r_eq=0 r_for=0 q_eq=0 q_for=0
  local -a words
  [[ "$tq" == *'${!'* ]] && return 1
  local re_set='(^|[^A-Za-z0-9_])(read|mapfile|readarray|getopts|select|printf|wait|declare|typeset|local|export|readonly)([[:blank:]][^;&|)'$'\n'']*|[;&|)'$'\n'']|$)'
  rest="$tq"
  while [[ "$rest" =~ $re_set ]]; do
    b="${BASH_REMATCH[2]}" seg="${BASH_REMATCH[3]}"
    rest="${rest#*"${BASH_REMATCH[0]}"}"
    [[ "$t" == *"\$'"* || "$t" == *'$"'* ]] && return 1
    if [[ "$b" == printf ]]; then
      re='(^|[[:blank:]])-[A-Za-z]*v[[:blank:]]*[^[:blank:]]*[$`{]'
      [[ "$seg" =~ $re ]] && return 1
      continue
    fi
    re='(^|[[:blank:]])-[A-Za-z]*n'
    [[ "$b" == declare || "$b" == typeset || "$b" == local ]] && [[ "$seg" =~ $re ]] && return 1
    read -ra words <<<"$seg"
    for w in ${words[@]+"${words[@]}"}; do
      [[ "$w" == ['<>']* || "$w" == [0-9]['<>']* ]] && continue
      [[ "${w%%=*}" == *[\$\`\{]* ]] && return 1
    done
  done
  re_set='(^|[^A-Za-z0-9_])(read|mapfile|readarray|getopts|select|printf|wait|declare|typeset|local|export|readonly)([^A-Za-z0-9_]|$)'
  local re_word_h='(^|[[:space:];&|(])$' re_for_h='(^|[[:space:];&|(])for[[:space:]]+$'
  local re_cmd_x='^[[:space:]]*[^[:space:]]*[$`]' re_opt_h='(^|[[:space:]])-$'
  post="$tq" head=""
  while [[ "$post" == *"$n"* ]]; do
    head+="${post%%"$n"*}"
    post="${post#*"$n"}"
    if [[ "$post" == [A-Za-z0-9_]* ]]; then
      :
    elif [[ "$head" == *[A-Za-z0-9_] ]]; then
      re='(^|[^A-Za-z0-9_])-[A-Za-z]+$'
      seg="${head##*[;&|($'\n']}"
      [[ "$head" =~ $re && ("$seg" =~ $re_set || "$seg" =~ $re_cmd_x) ]] && return 1
    elif [[ "$head" == *'$' || "$head" == *'${' || "$head" == *'${#' ]]; then
      [[ "$head" == *'${' && ("$post" == =* || "$post" == :=* || "$post" == '['*) ]] && return 1
    elif [[ "$head" =~ $re_opt_h ]]; then
      :
    elif [[ "$head" =~ $re_for_h ]]; then
      q_for=$((q_for + 1))
    elif [[ "$head" =~ $re_word_h && "$post" == =* ]]; then
      q_eq=$((q_eq + 1))
    else
      return 1
    fi
    head+="$n"
  done
  re="(^|[[:space:];&|(\"'])${n}=(\"[^\"]*\"|'[^']*'|[^[:space:];&|)\"']*)"
  while [[ "$t" =~ $re ]]; do
    v="${BASH_REMATCH[2]}"
    t="${t#*"${BASH_REMATCH[0]}"}"
    r_eq=$((r_eq + 1))
    [[ "${BASH_REMATCH[1]}" == [\"\'] && "$t" == [[:blank:]]* ]] && return 1
    [[ -z "$t" || "$t" == [[:space:]\;\&\|\)]* ]] || return 1
    [[ "$v" == *'('* || "$v" == *'`'* || "$v" == *\\* ]] && return 1
    [[ "$v" == [\"\']* ]] && v="${v:1:${#v}-2}"
    [[ "$v" == *[[:space:]]* ]] && return 1
    self_ref=0
    while [[ "$v" =~ $re_ref ]]; do
      ref="${BASH_REMATCH[1]}"
      v="${v/"${BASH_REMATCH[0]}"/}"
      if [[ "$ref" == "$n" ]]; then
        self_ref=1
      else
        rdt_name_set "$ref" $(($2 + 1)) || return 1
      fi
    done
    [[ "$v" == *\$* ]] && return 1
    ((self_ref)) || grounded=1
  done
  t="$COMMAND"
  re="(^|[[:space:];&|(\"'])for[[:space:]]+${n}([^A-Za-z0-9_][[:space:]]*(in[[:space:]]+[^;"$'\n'"]*)?|$)"
  while [[ "$t" =~ $re ]]; do
    v="${BASH_REMATCH[3]}"
    t="${t#*"${BASH_REMATCH[0]}"}"
    r_for=$((r_for + 1))
    [[ -n "$v" && "$v" != *[\`\"\'\\]* && "$v" != *'$('* ]] || return 1
    grounded=1
  done
  ((r_eq == q_eq && r_for == q_for)) || return 1
  ((grounded))
}

rdt_led_by_unbound() {
  local name re_plain='^\$([A-Za-z_][A-Za-z0-9_]*|[0-9]|[@*#?$!-])' re_brace='^\$\{([A-Za-z_][A-Za-z0-9_]*)\}' re_safe='^\$\{[A-Za-z_][A-Za-z0-9_]*:\?'
  [[ "$1" =~ $re_safe ]] && return 1
  if [[ "$1" =~ $re_plain || "$1" =~ $re_brace ]]; then
    name="${BASH_REMATCH[1]}"
    [[ "$name" == "HOME" || "$name" == "TMPDIR" ]] && return 1
    [[ "$name" =~ ^[A-Za-z_] ]] || return 0
    rdt_name_set "$name" 0 && return 1
    return 0
  fi
  [[ "$1" == '${'* ]]
}

rdt_lit_bind() {
  local c="$1" ch="$RDT_LIT_CH" lit n t u re
  lit="(${ch}+|'${ch}+'|\"${ch}+\")"
  re="^([A-Za-z_][A-Za-z0-9_]*)=${lit}[[:blank:]]*(&&|;|"$'\n'")"
  [[ "$c" =~ $re ]] || return 1
  n="${BASH_REMATCH[1]}"
  lit="${BASH_REMATCH[2]}"
  t="${c#"${BASH_REMATCH[0]}"}"
  [[ "$n" =~ $RDT_LIT_SPECIAL_RE ]] && return 1
  re="(^|[^A-Za-z0-9_])${n}(\\[|\\+?=|:=)"
  [[ "$t" =~ $re ]] && return 1
  u="\\\$(${n}|\\{${n}\\})(/${ch}*)?"
  re="(^|[[:space:];&|(])(\"${u}\"|${u})([[:space:];&|)]|\$)"
  while [[ "$t" =~ $re ]]; do
    t="${t/"${BASH_REMATCH[0]}"/"${BASH_REMATCH[1]} ${BASH_REMATCH[7]}"}"
  done
  [[ "$t" == *[\\\'\"\$\`*?[{}]* ]] && return 1
  [[ "$lit" == [\'\"]* ]] && lit="${lit:1:${#lit}-2}"
  [[ "$lit" == -* ]] && return 1
  RDT_LIT_NAME="$n"
  RDT_LIT_VAL="$lit"
}

rdt_lit_forbidden() {
  local f="$1" ch='[A-Za-z0-9_.@%+,:-]' i
  local re="(^|[[:space:];&|(])([A-Za-z_][A-Za-z0-9_]*=[\"']?)(${ch}*/${RDT_LIT_CH}*)"
  for ((i = 0; i <= RDT_LIT_MAX_STMTS; i++)); do
    [[ "$f" =~ $re ]] || break
    f="${f/"${BASH_REMATCH[0]}"/"${BASH_REMATCH[1]}${BASH_REMATCH[2]}_"}"
  done
  ((i <= RDT_LIT_MAX_STMTS)) || return 0
  [[ "$f" =~ $RDT_LIT_FORBID_RE ]]
}

rdt_lit_shape() {
  local c="$1" stmt re i
  re="^[^;"$'\n'"]*[;"$'\n'"][[:space:]]*"
  c="${c#"${c%%[![:space:]]*}"}"
  c="${c%"${c##*[![:space:]]}"}"
  [[ "$TOOL_NAME" != "PowerShell" ]] && ! rdt_lit_forbidden "$c" || return 0
  for ((i = 0; i <= RDT_LIT_MAX_STMTS; i++)); do
    rdt_lit_bind "$c" && return 0
    [[ "$c" =~ $re ]] || return 0
    stmt="${BASH_REMATCH[0]}"
    [[ "$stmt" == *[\&\|#\(\)\\\'\"\$\`*?[{}!]* || "$stmt" == *'<<'* || "$stmt" =~ $RDT_LIT_RESERVED_RE ]] && return 0
    c="${c#"$stmt"}"
  done
}

rdt_reading_to() {
  local __ua_s="$2" __ua_o="" __ua_in __ua_w __ua_i __ua_hit=1
  local __ua_re='^([A-Za-z_][A-Za-z0-9_]*):?([-?=+])'
  while [[ "$__ua_s" == *'${'* ]]; do
    __ua_o+="${__ua_s%%'${'*}"
    __ua_s="${__ua_s#*'${'}"
    if ! rdt_close_brace_to __ua_i "$__ua_s"; then
      __ua_o+='${'
      break
    fi
    __ua_in="${__ua_s:0:__ua_i}"
    if [[ "$__ua_in" =~ $__ua_re ]] && [[ "$3" == set || "${BASH_REMATCH[2]}" != '?' ]]; then
      __ua_w="${__ua_in:${#BASH_REMATCH[0]}}"
      if [[ -n "${4:-}" ]]; then
        [[ "$__ua_w" == *[\'\"\\\`]* || "$__ua_w" == *'$('* ]] && return 2
      fi
      case "$3:${BASH_REMATCH[2]}" in
        set:+ | unset:- | unset:=)
          [[ "$__ua_w" == *"\$'"* || "$__ua_w" == *'$"'* ]] && return 3
          __ua_o+="${__ua_w//[\'\"\\]/}"
          ;;
        unset:+) ;;
        *) __ua_o+="\${${BASH_REMATCH[1]}}" ;;
      esac
      __ua_hit=0
    else
      __ua_o+="\${$__ua_in}"
    fi
    __ua_s="${__ua_s:__ua_i+1}"
  done
  printf -v "$1" '%s' "$__ua_o$__ua_s"
  return "$__ua_hit"
}

rdt_join_split_to() {
  local __js_s="$2" __js_o="" __js_m __js_hit=1
  local __js_re='"(\$[A-Za-z_][A-Za-z0-9_]*|\$\{[A-Za-z_][A-Za-z0-9_]*\})"(/'"$RDT_LIT_CH"'*)'
  while [[ "$__js_s" =~ $__js_re ]]; do
    __js_m="${BASH_REMATCH[0]}"
    __js_o+="${__js_s%%"$__js_m"*}\"${BASH_REMATCH[1]}${BASH_REMATCH[2]}\""
    __js_s="${__js_s#*"$__js_m"}"
    __js_hit=0
  done
  printf -v "$1" '%s' "$__js_o$__js_s"
  return "$__js_hit"
}

rdt_lit_case_bind() {
  local c="$COMMAND" k rc hit=1
  RDT_LIT_NAME=""
  RDT_LIT_VAL=""
  for ((k = 0; k < MAX_READING_PASSES; k++)); do
    rdt_reading_to c "$c" "$1" strict
    rc=$?
    ((rc < 2)) || return 1
    ((rc == 0)) || break
    hit=0
  done
  rdt_join_split_to c "$c" && hit=0
  ((hit == 0)) || return 1
  rdt_lit_shape "$c"
}

# shellcheck disable=SC2154 # false-positive: RDT_SRC_WORDS is local to the scanner that calls this
rdt_is_source_word() {
  local w
  for w in ${RDT_SRC_WORDS[@]+"${RDT_SRC_WORDS[@]}"}; do [[ "$w" != "$1" ]] || return 0; done
  return 1
}

rdt_has_wildcard() { [[ "$1" == *[*?[\\]* ]]; }

rdt_wildcard_matches() { rdt_has_wildcard "$1" && compgen -G "$1" >/dev/null; }

rdt_on_disk() { [[ -e "$1" || -L "$1" ]] || rdt_wildcard_matches "$1"; }

rdt_known_paths() {
  RDT_BX=("$1")
  [[ "$1" != *'{'* ]] || rdt_brace_expand "$1" || rdt_block "brace" "'$2'"
}

# shellcheck disable=SC2154 # false-positive: rdt_depth and rdt_in_subst belong to the scanner that calls this, HOOK_BIND_* to hook-bash-parse.sh
rdt_check_known() {
  local word="${3:-}$1" v x RDT_KNOWN_WORD=""
  local -a known=() failed=()
  [[ "$TOOL_NAME" != "PowerShell" && "$1" == *'$'* ]] && ((rdt_depth == 1 && rdt_in_subst == 0 && ${rdt_hd_run:-0} == 0)) || return 1
  rdt_is_source_word "$word" || return 1
  [[ -n "${3:-}" ]] || RDT_KNOWN_WORD="$word"
  if ! hook::bash_binding "$word" "$COMMAND"; then
    [[ "$HOOK_BIND_KIND" == unset ]] && ((${2:-0} < 2)) && rdt_block "bare-variable" "$1"
    [[ "$HOOK_BIND_KIND" == risky ]] && ((${2:-0} == 2)) || return 1
    known=("${HOOK_BIND_VALUES[@]}")
    for v in "${known[@]}"; do rdt_check_reading "${v#"${3:-}"}" "$2" "$1" "" ""; done
    return 1
  fi
  known=("${HOOK_BIND_VALUES[@]}")
  if [[ "$HOOK_BIND_KIND" == mktemp ]]; then
    for v in "${known[@]}"; do [[ "$v" == /* || "$v" == '$HOME/'* ]] || break; done
    if [[ "$v" == /* || "$v" == '$HOME/'* ]]; then
      # shellcheck source=block-root-delete-target-own-folders.sh
      source "$_RDT_DIR/block-root-delete-target-own-folders.sh" || exit 70
      rdt_may_move_in || return 0
    fi
  fi
  failed=(${HOOK_BIND_IF_FAILED[@]+"${HOOK_BIND_IF_FAILED[@]}"})
  for v in "${known[@]}"; do
    rdt_known_paths "${v#"${3:-}"}" "$1"
    for x in "${RDT_BX[@]}"; do
      [[ -z "$x" ]] || rdt_check_reading "$x" "$2" "$x" "" ""
    done
  done
  for v in ${failed[@]+"${failed[@]}"}; do
    rdt_known_paths "${v#"${3:-}"}" "$1"
    for x in "${RDT_BX[@]}"; do
      ! rdt_on_disk "$x" || rdt_block "bare-variable" "$1"
    done
  done
}

rdt_check_operand() {
  ! rdt_check_known "$1" "$2" "${3:-}" || return 0
  rdt_check_reading "$1" "$2" "$1" "$RDT_LIT_NAME" "$RDT_LIT_VAL"
  [[ "$TOOL_NAME" != "PowerShell" ]] || ((RDT_PS_BASHC)) || return 0
  rdt_check_case "$1" "$2" set "$RDT_LIT_SET_NAME" "$RDT_LIT_SET_VAL"
  rdt_check_case "$1" "$2" unset "$RDT_LIT_UNSET_NAME" "$RDT_LIT_UNSET_VAL"
  return 0
}

rdt_check_case() {
  local w="$1" k rc hit=1
  for ((k = 0; k < MAX_READING_PASSES; k++)); do
    rdt_reading_to w "$w" "$3"
    rc=$?
    ((rc == 3)) && rdt_block "bare-variable" "$1"
    ((rc == 0)) || break
    hit=0
  done
  ((hit == 0)) || [[ "$4" != "$RDT_LIT_NAME" ]] || return 0
  rdt_check_reading "$w" "$2" "$1" "$4" "$5"
}

rdt_check_reading() {
  local w="$1" n="$4" norm raw
  if [[ -n "$n" ]] && ((rdt_depth == 1 && rdt_in_subst == 0)); then
    case "$w" in
      "\$$n" | "\$$n"/*) w="$5${w#"\$$n"}" ;;
      "\${$n}" | "\${$n}"/*) w="$5${w#"\${$n}"}" ;;
      *) ;;
    esac
  fi
  rdt_normalize_to norm "$w"
  if rdt_is_root "$norm"; then
    rdt_block "root-operand" "$norm"
  fi
  rdt_strip_tail_to raw "${w,,}"
  if rdt_bare_var "$norm" || rdt_bare_var "$raw"; then
    rdt_block "bare-variable" "$3"
  fi
  if ((${2:-0} < 2)) && { [[ "$TOOL_NAME" != "PowerShell" ]] || ((RDT_PS_BASHC)); } && rdt_led_by_unbound "$w"; then
    rdt_block "bare-variable" "$3"
  fi
  if ((RDT_ARM)); then
    ((RDT_CWD_NUL)) && rdt_block "nul-field" "cwd"
    rdt_deadline
    rdt_here_to raw "$RDT_HERE"
    [[ " $raw " != *' any '* ]] || raw=""
    RDT_P_HERE+=("$raw")
    RDT_P_TEXT+=("$w")
    RDT_P_Q+=("$2")
    RDT_P_NORIG+=("${#RDT_ORIGINS[@]}")
    RDT_P_UNK+=("$rdt_cd_unknown")
    RDT_P_REF+=("$rdt_cd_refuse")
    RDT_P_SUB+=("$rdt_in_subst")
    RDT_P_WT+=("$RDT_WTRM")
    RDT_P_WTC+=("$RDT_WTC")
    RDT_P_WTN+=("$RDT_WTN")
    RDT_P_MV+=("$RDT_MVSRC")
    RDT_P_LINKS+=("$RDT_LN_N")
    RDT_P_WORD+=("$RDT_KNOWN_WORD")
    # shellcheck disable=SC2034 # false-positive: RDT_P_PSDOT is read by rdt_judge_pending in judge.sh
    ((RDT_PS_BASHC)) || RDT_P_PSDOT=1
  fi
  return 0
}

rdt_brace_expand() {
  RDT_BX=()
  rdt_brace_rec "$1"
}

rdt_brace_rec() {
  local s="$1" n=${#1} i=0 j d st c pre post
  local -a parts=()
  local re_seq='^(-?[0-9]+\.\.-?[0-9]+|[A-Za-z]\.\.[A-Za-z])(\.\.-?[0-9]+)?$'
  while ((i < n)); do
    c="${s:i:1}"
    if [[ "$c" == '$' && "${s:i+1:1}" == '{' ]]; then
      d=0
      for ((j = i + 1; j < n; j++)); do
        case "${s:j:1}" in
          '{') d=$((d + 1)) ;;
          '}')
            d=$((d - 1))
            ((d == 0)) && break
            ;;
          *) ;;
        esac
      done
      ((j < n)) || break
      i=$j
    elif [[ "$c" == '{' ]]; then
      rdt_deadline
      d=0
      parts=()
      st=$((i + 1))
      for ((j = i; j < n; j++)); do
        case "${s:j:1}" in
          '{') d=$((d + 1)) ;;
          '}')
            d=$((d - 1))
            if ((d == 0)); then
              parts+=("${s:st:j-st}")
              break
            fi
            ;;
          ,)
            if ((d == 1)); then
              parts+=("${s:st:j-st}")
              st=$((j + 1))
            fi
            ;;
          *) ;;
        esac
      done
      if ((j < n)); then
        if ((${#parts[@]} > 1)); then
          pre="${s:0:i}"
          post="${s:j+1}"
          for c in "${parts[@]}"; do
            rdt_brace_rec "$pre$c$post" || return 2
          done
          return 0
        fi
        [[ "${parts[0]}" =~ $re_seq ]] && return 2
      fi
    fi
    i=$((i + 1))
  done
  RDT_BX+=("$s")
  ((${#RDT_BX[@]} <= MAX_BRACE)) || return 2
  return 0
}

rdt_delete_operand() {
  local w="$1" q="$2" x
  local -a bx=()
  [[ "$w" == "$RDT_IX_HOLE" ]] && rdt_block "interp-unplaceable" "a path the code computes"
  if [[ -z "$w" ]]; then
    ((q == 1)) && rdt_block "root-operand" "/"
    rdt_block "empty-operand"
  fi
  ((${#w} > MAX_OPERAND_LEN)) && rdt_block "operand-too-long" "an operand of ${#w} bytes"
  x="${w//[^\/\\]/}"
  ((${#x} > MAX_OPERAND_DEPTH)) && rdt_block "operand-too-long" "an operand with ${#x} path separators"
  if [[ "$w" == *'{'* ]] && ((q != 2 && q != 3)); then
    x="${w//[^\{]/}"
    ((${#w} > MAX_BRACE_WORD || ${#x} > MAX_BRACE_OPEN)) && rdt_block "brace-too-large" "of ${#w} bytes with ${#x} braces"
    rdt_brace_expand "$w" || rdt_block "brace" "'$w'"
    if ((${#RDT_BX[@]} != 1)) || [[ "${RDT_BX[0]}" != "$w" ]]; then
      bx=(${RDT_BX[@]+"${RDT_BX[@]}"})
      ! rdt_check_known "$w" "$q" "${3:-}" || return 0
      ((q == 1)) && rdt_block "brace" "'$w'"
      for x in ${bx[@]+"${bx[@]}"}; do
        [[ -n "$x" ]] && rdt_check_operand "$x" 0
      done
      return 0
    fi
  fi
  rdt_check_operand "$w" "$q" "${3:-}"
}

rdt_init_lit() {
  rdt_lit_shape "$COMMAND"
  RDT_LIT_SET_NAME="$RDT_LIT_NAME"
  RDT_LIT_SET_VAL="$RDT_LIT_VAL"
  RDT_LIT_UNSET_NAME="$RDT_LIT_NAME"
  RDT_LIT_UNSET_VAL="$RDT_LIT_VAL"
  if [[ -z "$RDT_LIT_NAME" ]]; then
    rdt_lit_case_bind set
    RDT_LIT_SET_NAME="$RDT_LIT_NAME"
    RDT_LIT_SET_VAL="$RDT_LIT_VAL"
    rdt_lit_case_bind unset
    RDT_LIT_UNSET_NAME="$RDT_LIT_NAME"
    RDT_LIT_UNSET_VAL="$RDT_LIT_VAL"
    RDT_LIT_NAME=""
    RDT_LIT_VAL=""
  fi
}
