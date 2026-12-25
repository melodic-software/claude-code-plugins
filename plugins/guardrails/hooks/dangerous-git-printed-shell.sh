# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: _HOOK_SELF and MAX_COMMAND_LEN belong to block-dangerous-git.sh, which sources this file

# shellcheck source=printed-shell.sh
source "$_HOOK_SELF/printed-shell.sh" || exit 70
# shellcheck source=command-lex.sh
source "$_HOOK_SELF/command-lex.sh" || exit 70

PRINTED_SPAN="block-dangerous-git: text the command prints into a shell"

refuse_printed() {
  printf '%s\n' "BLOCKED: the text this command prints into a shell is too long to check. Run the printed commands directly." >&2
  emit_tel "blocked" "printed-too-long"
  exit 2
}

load_interp_lexer() {
  # shellcheck source=block-root-delete-target-interp-lex.sh
  source "$_HOOK_SELF/block-root-delete-target-interp-lex.sh" || exit 70
  RDT_T0=-1
  # shellcheck disable=SC2329 # false-positive: the sourced lexer calls it
  rdt_block() { refuse_printed; }
}

names_git() {
  local bare="${1//[\'\"\\]/}"
  [[ "${bare,,}" == *git* ]]
}

judge_printed_text() {
  names_git "$1" || return 0
  ((${#1} <= MAX_COMMAND_LEN)) || refuse_printed
  # shellcheck disable=SC2034 # false-positive: read by hook::_bps_refuse in hook-bash-parse.sh
  local HOOK_BPS_SPAN="$PRINTED_SPAN"
  local -a PRINTED_NAMES=() PRINTED_VALUES=()
  walk_text "$1"
}

judge_printed_code() {
  names_git "$2" || return 0
  guard::printed_strings "$1" "$2" names_git judge_printed_text || refuse_printed
}

judge_printed_feed() {
  local text="${1:1}" decoded len
  case "$1" in
    x) refuse_printed ;;
    p*)
      len="${text%%:*}"
      text="${text#*:}"
      judge_printed_feed "${text:0:len}"
      judge_printed_feed "${text:len}"
      ;;
    [et]*)
      judge_printed_text "$text"
      if [[ "$1" == e* && "$text" == *\\* ]]; then
        printf -v decoded '%b' "$text"
        [[ "$decoded" == "$text" ]] || judge_printed_text "$decoded"
      fi
      ;;
    i*) judge_printed_code "${text:0:2}" "${text:2}" ;;
    h*) printed_heredocs+=("$text") ;;
    *) ;;
  esac
}

judge_printed_heredocs() {
  local kind body
  local -a hdb=(${HOOK_HEREDOC_BODIES[@]+"${HOOK_HEREDOC_BODIES[@]}"}) RDT_IX_BODIES=()
  ((${#hdb[@]})) || return 0
  load_interp_lexer
  hook::_c_locale rdt_ix_slice "$1" "${!hdb[@]}"
  for kind in "${printed_heredocs[@]}"; do
    for body in "${RDT_IX_BODIES[@]}"; do
      if [[ "$kind" == sh ]]; then judge_printed_text "$body"; else judge_printed_code "$kind" "$body"; fi
    done
  done
}

printed_stdin_to() {
  local k op="" target=""
  for ((k = 0; k < ${#HOOK_SEG_REDIR_OP[@]}; k++)); do
    [[ "${HOOK_SEG_REDIR_OP[k]}" == '<'* && "${HOOK_SEG_REDIR_FD[k]:-0}" == 0 ]] || continue
    op="${HOOK_SEG_REDIR_OP[k]}"
    target="${HOOK_SEG_REDIR_TARGET[k]-}"
  done
  printf -v "$1" '%s' "$op"
  printf -v "$2" '%s' "$target"
}

# shellcheck disable=SC2034 # false-positive: words, n, lang, code and stdin are read and set by rdt_interp_code
printed_class() {
  local stdin_op="$1" stdin_text="$2" head lang="" stdin=0 n joined
  shift 2
  local -a words=("$@") code=()
  n=$#
  printed_out=""
  ((n)) && guard::printed_stdout_kept || return 0
  guard::lex_basename_to head "$1"
  case "$head" in
    echo | print | printf) guard::printed_feed_to printed_out "$head" "${@:2}" ;;
    cat)
      shift
      while [[ "${1-}" == - ]]; do shift; done
      (($# == 0)) || return 0
      case "$stdin_op" in
        '<<' | '<<-') printed_out=hsh ;;
        '<<<') printed_out="t$stdin_text" ;;
        *) ;;
      esac
      ;;
    python | python[0-9]* | py | pypy | pypy[0-9]* | node | nodejs | perl | perl[0-9]* | ruby | ruby[0-9]*)
      load_interp_lexer
      rdt_interp_code 0 "$head"
      if ((stdin && ${#code[@]} == 0)); then
        case "$stdin_op" in
          '<<' | '<<-') printed_out="h$lang" ;;
          '<<<') code=("$stdin_text") ;;
          *) ;;
        esac
      fi
      if ((${#code[@]})); then
        printf -v joined '%s\n' "${code[@]}"
        printed_out="i$lang$joined"
      fi
      ;;
    *) ;;
  esac
}

walk_segment() {
  local printed_out="" feed="$printed_prev" stdin_op stdin_text
  local -a unwrapped=()
  guard::lex_unwrap_to unwrapped guard::lex_basename_to '[&!{]|if|while|until|do|then|else|elif' "$@"
  printed_stdin_to stdin_op stdin_text
  [[ -z "$stdin_op" ]] || feed=""
  printed_class "$stdin_op" "$stdin_text" ${unwrapped[@]+"${unwrapped[@]}"}
  guard::printed_note "$@"
  check_segment "$@"
  if [[ -n "$feed" ]] && guard::printed_shell_reads_stdin ${unwrapped[@]+"${unwrapped[@]}"}; then
    judge_printed_feed "$feed"
  fi
  printed_prev="$printed_out"
}

walk_text() {
  local sink_re='[|](.*[^A-Za-z0-9_])?(sh|bash|zsh|dash|ksh|mksh|source|[.])([^A-Za-z0-9_]|$)'
  if [[ ! "${1,,}" =~ $sink_re ]]; then
    hook::bash_parse_segments "$1" check_segment
    return
  fi
  local printed_prev=""
  local -a printed_heredocs=()
  local -a PRINTED_NAMES=(${PRINTED_NAMES[@]+"${PRINTED_NAMES[@]}"}) PRINTED_VALUES=(${PRINTED_VALUES[@]+"${PRINTED_VALUES[@]}"})
  hook::bash_parse_segments "$1" walk_segment
  ((${#printed_heredocs[@]} == 0)) || judge_printed_heredocs "$1"
}
