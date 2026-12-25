# shellcheck shell=bash

[[ -n "${_GUARD_PRINTED_SHELL_LOADED:-}" ]] && return 0
_GUARD_PRINTED_SHELL_LOADED=1

PRINTED_NAMES=()
PRINTED_VALUES=()
PRINTED_MAX_LEN=16384
PRINTED_MAX_STRINGS=32

guard::printed_note() {
  local w name add v k
  case "${1-}" in
    export | declare | typeset | readonly | local) shift ;;
    *)
      for w in "$@"; do
        [[ "$w" =~ ^[A-Za-z_][A-Za-z0-9_]*\+?= ]] || return 0
      done
      ;;
  esac
  for w in "$@"; do
    [[ "$w" =~ ^([A-Za-z_][A-Za-z0-9_]*)(\+?)= ]] || continue
    name="${BASH_REMATCH[1]}"
    add="${BASH_REMATCH[2]}"
    guard::printed_expand_to v "${w:${#BASH_REMATCH[0]}}"
    if [[ -n "$add" ]]; then
      for ((k = ${#PRINTED_NAMES[@]} - 1; k >= 0; k--)); do
        [[ "${PRINTED_NAMES[k]}" == "$name" ]] || continue
        v="${PRINTED_VALUES[k]}$v"
        break
      done
    fi
    PRINTED_NAMES+=("$name")
    PRINTED_VALUES+=("$v")
  done
}

guard::printed_expand_to() {
  local __pe_dest="$1" __pe_s="$2" __pe_out="" __pe_pre __pe_hit __pe_n __pe_k
  local __pe_re='^([^$]*)[$]([{]([A-Za-z_][A-Za-z0-9_]*)[}]|([A-Za-z_][A-Za-z0-9_]*))'
  while [[ "$__pe_s" == *'$'* ]] && ((${#__pe_out} <= PRINTED_MAX_LEN)); do
    if [[ "$__pe_s" =~ $__pe_re ]]; then
      __pe_pre="${BASH_REMATCH[1]}"
      __pe_n="${BASH_REMATCH[3]}${BASH_REMATCH[4]}"
      __pe_hit="${BASH_REMATCH[0]:${#__pe_pre}}"
      __pe_s="${__pe_s:${#BASH_REMATCH[0]}}"
      for ((__pe_k = ${#PRINTED_NAMES[@]} - 1; __pe_k >= 0; __pe_k--)); do
        [[ "${PRINTED_NAMES[__pe_k]}" == "$__pe_n" ]] || continue
        __pe_hit="${PRINTED_VALUES[__pe_k]}"
        break
      done
      __pe_out+="$__pe_pre$__pe_hit"
    else
      __pe_out+="${__pe_s%%'$'*}\$"
      __pe_s="${__pe_s#*'$'}"
    fi
  done
  printf -v "$__pe_dest" '%s' "$__pe_out$__pe_s"
}

guard::printed_text_to() {
  local __pt_dest="$1" __pt_head="$2" __pt_out IFS=' '
  shift 2
  printf -v "$__pt_dest" '%s' ""
  case "$__pt_head" in
    echo)
      while (($#)) && [[ "$1" =~ ^-[neE]+$ ]]; do shift; done
      printf -v "$__pt_dest" '%s' "e$*"
      ;;
    print)
      while (($#)) && [[ "$1" == -* ]]; do
        if [[ "$1" == - || "$1" == -- ]]; then
          shift
          break
        fi
        [[ "$1" =~ ^-[A-Za-z]+[0-9]*$ ]] || break
        [[ "$1" == *[vszS]* ]] && return 0
        if [[ "$1" == *f* ]]; then
          shift
          guard::printed_text_to "$__pt_dest" printf -- "$@"
          return
        fi
        [[ "$1" == *[lNcCaA]* ]] && IFS=$'\n'
        [[ "$1" == *[uCx] ]] && (($# > 1)) && shift
        shift
      done
      printf -v "$__pt_dest" '%s' "e$*"
      ;;
    printf)
      if [[ "${1-}" == -- ]]; then shift; elif [[ "${1-}" == -* ]]; then return 0; fi
      (($#)) || return 0
      [[ "$1" =~ %[^sb%] || "$1" =~ %$ ]] && return 0
      __pt_out="$*"
      if ((${#1} * $# + ${#__pt_out} > PRINTED_MAX_LEN)); then
        printf -v "$__pt_dest" x
        return 0
      fi
      # shellcheck disable=SC2059 # false-positive: the command's own format, written out as that printf would
      printf -v __pt_out -- "$@" 2>/dev/null || return 0
      printf -v "$__pt_dest" '%s' "t$__pt_out"
      ;;
    *) ;;
  esac
}

guard::printed_feed_to() {
  local __pf_dest="$1" __pf_head="$2" __pf_raw __pf_exp __pf_w __pf_new=0
  local -a __pf_words=()
  shift 2
  guard::printed_text_to __pf_raw "$__pf_head" "$@"
  for __pf_w in "$@"; do
    guard::printed_expand_to __pf_exp "$__pf_w"
    [[ "$__pf_exp" == "$__pf_w" ]] || __pf_new=1
    __pf_words+=("$__pf_exp")
  done
  if ((__pf_new)) && [[ "$__pf_raw" != x ]]; then
    guard::printed_text_to __pf_exp "$__pf_head" "${__pf_words[@]}"
    if [[ -z "$__pf_raw" || "$__pf_exp" == x ]]; then
      __pf_raw="$__pf_exp"
    elif [[ -n "$__pf_exp" ]]; then
      __pf_raw="p${#__pf_raw}:$__pf_raw$__pf_exp"
    fi
  fi
  printf -v "$__pf_dest" '%s' "$__pf_raw"
}

guard::printed_stdout_kept() {
  local k
  for ((k = 0; k < ${#HOOK_SEG_REDIR_OP[@]}; k++)); do
    [[ "${HOOK_SEG_REDIR_OP[k]}" == '>'* && "${HOOK_SEG_REDIR_FD[k]:-1}" == 1 ]] && return 1
  done
  return 0
}

guard::printed_shell_reads_stdin() {
  (($#)) || return 1
  local c="${1##*/}" stdin_re='^/(dev/stdin|dev/fd/0|proc/self/fd/0)$'
  shift
  c="${c,,}"
  case "${c%.exe}" in
    source | .)
      [[ "${1-}" =~ $stdin_re ]]
      return
      ;;
    bash | sh | zsh | dash | ksh | mksh) ;;
    *) return 1 ;;
  esac
  while (($#)); do
    case "$1" in
      -- | -)
        shift
        break
        ;;
      -o | +o | -O | +O | --rcfile | --init-file)
        shift
        (($# == 0)) || shift
        ;;
      [-+]?*)
        if [[ "$1" =~ ^-[A-Za-z]+$ ]]; then
          [[ "$1" == *c* ]] && return 1
          [[ "$1" == *s* ]] && return 0
        fi
        shift
        ;;
      *) break ;;
    esac
  done
  (($# == 0)) || [[ "$1" =~ $stdin_re ]]
}

# shellcheck disable=SC2034 # false-positive: the parser sets these, and the locals keep the caller's own values
guard::printed_parses() {
  local __hu_bps_in="" HOOK_BPS_PARSES=0 HOOK_BPS_BACKQUOTES=0
  local -a HOOK_SEG_WORD_QUOTED=() HOOK_SEG_REDIR_OP=() HOOK_SEG_REDIR_FD=() HOOK_SEG_REDIR_TARGET=()
  local -a HOOK_SEG_REDIR_QUOTED=() HOOK_SEG_REDIR_OPAQUE=() HOOK_HEREDOC_BODIES=()
  hook::bash_parse_segments_shfmt "$1" : 1
}

# shellcheck disable=SC2034,SC2154 # false-positive: rdt_ix_lex reads lang and fills ix_v, ix_k, ix_m and ix_cm
guard::printed_strings() {
  local lang="$1" want="$3" judge="$4" ix_m="" ix_cm="" k v l seen=0 HOOK_BPS_MEMO=1
  local -a ix_v=() ix_k=() lines=()
  rdt_ix_lex "$2"
  for ((k = 0; k < ${#ix_v[@]}; k++)); do
    v="${ix_v[k]}"
    [[ "${ix_k[k]}" == [ud] ]] && printf -v v '%b' "$v"
    [[ "$v" == *[[:space:]]* ]] || continue
    "$want" "$v" || continue
    ((++seen <= PRINTED_MAX_STRINGS)) || return 1
    if guard::printed_parses "$v"; then
      "$judge" "$v"
      continue
    fi
    [[ "$v" == *$'\n'* ]] || continue
    mapfile -t lines <<<"$v"
    for l in "${lines[@]}"; do
      "$want" "$l" || continue
      ((++seen <= PRINTED_MAX_STRINGS)) || return 1
      guard::printed_parses "$l" && "$judge" "$l"
    done
  done
  return 0
}
