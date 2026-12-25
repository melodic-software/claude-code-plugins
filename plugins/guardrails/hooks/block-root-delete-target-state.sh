# shellcheck shell=bash
# shellcheck disable=SC2034 # false-positive: shared constants and state read across sibling block-root-delete-target-*.sh modules

[[ -n "${_RDT_STATE_LOADED:-}" ]] && return 0
_RDT_STATE_LOADED=1

: "${INPUT:=}"
: "${COMMAND:=}"
: "${TOOL_NAME:=Bash}"
: "${PAYLOAD_CWD:=}"
: "${RDT_CWD_NUL:=0}"
: "${MAX_COMMAND_LEN:=16384}"
: "${MAX_SUBST_DEPTH:=32}"
: "${MAX_SEGMENT_DEPTH:=24}"
: "${MAX_SEGMENTS:=1024}"
: "${RDT_DEADLINE:=25}"
: "${RDT_DEADLINE_ABS:=50}"
: "${start:=}"
: "${HOOK_SHELL_C_OPERAND:=}"
: "${HOOK_BPS_TIMEOUT:=5}"
: "${HOOK_BPS_ZSH_FOR:=}"
: "${HOOK_BPS_ZSH_AS:=}"
[[ -v HOOK_SEG_REDIR_OP ]] || HOOK_SEG_REDIR_OP=()
[[ -v HOOK_HEREDOC_BODIES ]] || HOOK_HEREDOC_BODIES=()
[[ -v _HOOK_TEMP_CANDS ]] || _HOOK_TEMP_CANDS=()
[[ -v HOOK_ENV_S_WORDS ]] || HOOK_ENV_S_WORDS=()
RDT_RU_U=0
RDT_PL_ABS=0
RDT_PL_FULL=""
RDT_PL_GLOB=""
RDT_FOUND=.found-by-name
RDT_FIND_NAME=
RDT_FIND_PATS=()
RDT_FIND_SW=()
RDT_FIND_RAW=()
RDT_FIND_SQ=()
RDT_FIND_Z=0
RDT_RU_CMDS=()
RDT_RU_ARGV=()
RDT_RU_QUOTED=()
RDT_TEMPC=()
RDT_ALLOWC=()
RDT_PDIRC=()
RDT_SDIRC=()
RDT_PNAME=()
RDT_SNAME=()
RDT_CLAUDEC=()
RDT_GLOB=()
RDT_WT=()
RDT_WT_GD=()
RDT_LINKS=()
RDT_LN_HERE=$'\001'
RDT_LN_OWNER=$'\002'
RDT_KNOWN_WORD=""
RDT_LN_ABS=()
RDT_LN_VALUES=()
RDT_LN_KIND=""
RDT_LN_TEXT=""
RDT_LN_RELATIVE=0

MAX_RESOLVED_WALKS=256
MAX_ORIGINS=32
MAX_TARGETS=512
MAX_GLOB=256
MAX_WORKTREES=256
RDT_NAME_SET_MAX=256
RDT_NAME_SET_FORBID_RE='(^|[^A-Za-z0-9_])IFS\+?=|(^|[;&|({'$'\n'']|(^|[[:space:]])(then|else|do|if|while|until|time|command|builtin|!))[[:space:]]*(eval|source)[[:space:]]|(^|[;&|({'$'\n''])[[:space:]]*\.[[:space:]]'
RDT_IX_HOLE=$'\001hole\002'
RDT_IX_PH_RE=$'^\001([scxud])([0-9]+)\002$'
RDT_IX_PH_ANY=$'\001([scxud])([0-9]+)\002'
RDT_IX_KWARG_RE=$'^([A-Za-z_][A-Za-z0-9_]*:([^:]|$)|:[A-Za-z_][A-Za-z0-9_]*[[:space:]]*=>|\001[sx][0-9]+\002[[:space:]]*=>)'
RDT_LS_ENTRY='(a file git ls-files lists)'
RDT_LIT_CH='[A-Za-z0-9_.@%+,:/-]'
RDT_LIT_RESERVED_RE='(^|[[:space:];])(if|then|elif|else|while|until|do|case|repeat)([[:space:];]|$)'
RDT_LIT_MAX_STMTS=64
RDT_LIT_FORBID_RE='(^|[^A-Za-z0-9_])(declare|typeset|local|readonly|export|set|shopt|setopt|alias|trap|printf|read|mapfile|readarray|eval|source|function|IFS|unset|for|select|getopts|let|wait|coproc|enable|compgen|foreach|vared|zparseopts|zstat|stat|integer|float|private|print|sysread|sysopen|strftime|zstyle|zformat|zregexparse|zselect|getln|zmodload|autoload)([^A-Za-z0-9_]|$)|(^|[;&|({[:space:]])\.([[:space:]]|$)|\(\)|\$\{!|<<<|\(\(|\$\[|\{[A-Za-z_][A-Za-z0-9_]*\}[<>]'
RDT_LIT_SPECIAL_RE='^(_.*|.*PATH|.*path|BASH.*|ZSH.*|zsh.*|LC_.*|COMP.*|READLINE.*|HIST.*|hist.*|PROMPT.*|prompt|R?PS[0-9]|dis_.*|IFS|HOME|PWD|OLDPWD|ENV|SHELL|SHELLOPTS|SHLVL|POSIXLY_CORRECT|GLOBIGNORE|EXECIGNORE|FIGNORE|fignore|TMPDIR|TMPPREFIX|DIRSTACK|dirstack|FUNCNAME|FUNCNEST|GROUPS|UID|EUID|GID|EGID|PPID|RANDOM|SRANDOM|SECONDS|LINENO|EPOCHSECONDS|EPOCHREALTIME|epochtime|OPTARG|OPTIND|REPLY|reply|MAPFILE|mapfile|PIPESTATUS|pipestatus|status|argv|ARGC|ARGV0|ERRNO|errnos|signals|options|parameters|commands|functions|aliases|builtins|modules|history|historywords|jobstates|jobtexts|jobdirs|nameddirs|userdirs|funcstack|funcfiletrace|funcsourcetrace|functrace|match|mbegin|mend|MATCH|MBEGIN|MEND|psvar|watch|sysparams|langinfo|terminfo|termcap|widgets|keymaps|patchars|reswords|USERNAME|LOGNAME|TTY|HOST|HOSTNAME|NULLCMD|READNULLCMD|TRY_BLOCK_ERROR|TRY_BLOCK_INTERRUPT|WORDCHARS|ZDOTDIR|LANG|TERM|TMOUT)$'
MAX_READING_PASSES=8
MAX_BRACE=64
MAX_BRACE_WORD=4096
MAX_BRACE_OPEN=128
MAX_OPERAND_LEN=4096
MAX_OPERAND_DEPTH=128
RDT_BPS_SPAN="block-root-delete-target: a substitution or heredoc body, or a program a shell reads, lifted from the command"
RDT_PS_COMMON=(debug verbose erroraction warningaction informationaction progressaction
  errorvariable warningvariable informationvariable outvariable outbuffer pipelinevariable
  db vb ea wa infa proga ev wv iv ov ob pv)

declare -A RDT_RES=()
declare -A RDT_WMAP=()
declare -A RDT_TREE=()
declare -A RDT_LN_READ=()
declare -A RDT_LN_OWNS=()

rdt_init_state() {
  rdt_depth=0
  rdt_segments=0
  rdt_fl_depth=0
  RDT_RU_POSIX=0
  rdt_abbr=0
  rdt_resolved=0
  RDT_NAME_SET_CALLS=0
  RDT_T0=-1
  rdt_cdpath=0
  [[ -n "${CDPATH:-}" ]] && rdt_cdpath=1
  rdt_cd_refuse=0
  RDT_ARM=0
  RDT_ORIGINS=()
  RDT_ORIGIN_OVERFLOW=0
  RDT_HERE=any
  RDT_NAMED=""
  RDT_CD_TO=""
  RDT_CD_SURE=0
  rdt_cd_unknown=0
  rdt_in_subst=0
  RDT_P_TEXT=()
  RDT_P_Q=()
  RDT_P_NORIG=()
  RDT_P_UNK=()
  RDT_P_REF=()
  RDT_P_HERE=()
  RDT_P_SUB=()
  RDT_P_WT=()
  RDT_WTRM=0
  RDT_P_WTC=()
  RDT_WTC=""
  RDT_P_WTN=()
  RDT_WTN=""
  RDT_P_MV=()
  RDT_MVSRC=0
  RDT_P_LINKS=()
  RDT_P_WORD=()
  RDT_KNOWN_WORD=""
  RDT_P_AS=()
  RDT_LN_N=0
  RDT_LW_TEXT=()
  RDT_LW_Q=()
  RDT_LW_ROLE=()
  RDT_LW_GROUP=()
  RDT_LW_NORIG=()
  RDT_LW_BIND=()
  RDT_LT_PATH=()
  RDT_LT_GROUP=()
  RDT_LT_ROLE=()
  RDT_LN_READ=()
  RDT_LN_OWNS=()
  RDT_LS_READ=()
  RDT_LS_PATH=()
  RDT_LS_GROUP=()
  RDT_LS_GLOB=()
  RDT_LS_NAME=()
  RDT_PS_BASHC=0
  RDT_P_PSDOT=0
  RDT_WIN=0
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32) RDT_WIN=1 ;;
    *) ;;
  esac
  RDT_DOTS=0
  RDT_HOME="${HOME:-}"
  RDT_HOME="${RDT_HOME//\\//}"
  RDT_RES=()
  RDT_WMAP=()
  RDT_TREE=()
  RDT_FW=()
  RDT_FRAW=()
  RDT_FQ=()
  RDT_FSRC=()
  rdt_seg_feed=none
  rdt_feed_in=none
  rdt_prev=""
  rdt_flat=1
  rdt_deleter=0
  rdt_fed=0
  RDT_LIT_NAME=""
  RDT_LIT_VAL=""
  RDT_LIT_SET_NAME=""
  RDT_LIT_SET_VAL=""
  RDT_LIT_UNSET_NAME=""
  RDT_LIT_UNSET_VAL=""
  rdt_scanned=0
  rdt_ps_piped=0
  RDT_PS_LIT=""
  rdt_ps_lit_kept=1
  RDT_IN_R=-1
  RDT_IN_HD=0
  RDT_HOMEC=""
  RDT_PROT=""
  RDT_WHY=""
  RDT_FORCED_RM=0
  RDT_PROT_A=()
  RDT_PROT_A_HOME=-1
  RDT_JSPC=""
  RDT_PROT_B=()
  RDT_PROT_AW=()
  RDT_PROT_BW=()
  RDT_SC_NEXT=""
  RDT_PL_SLASH=0
  RDT_PL_ENUM=""
  RDT_PL_MODE=""
  RDT_FIND_OUT=""
  RDT_FIND_PATS=()
  RDT_BOUND_UNSET=()
  rdt_text_feed=""
  rdt_sink=0
  rdt_sink_lit=0
  rdt_dec_wait=0
  rdt_hd_lang=()
  rdt_hd_st=()
  rdt_hd_here=()
  rdt_hd_seen=()
  rdt_hd_n=0
  rdt_dec_prev=0
  rdt_ps_feed=()
  rdt_ps_feed_in=0
  rdt_ps_grp=()
  rdt_ps_lvl_item=0
  rdt_ps_pass=0
  rdt_ps_lvl_dec=0
  ix_m=""
}

rdt_deadline() {
  ((RDT_T0 >= 0)) || RDT_T0=$SECONDS
  ((SECONDS - RDT_T0 < RDT_DEADLINE && SECONDS < RDT_DEADLINE_ABS)) || rdt_block "too-slow"
}

rdt_charge_scan() {
  rdt_scanned=$((rdt_scanned + ${#1}))
  ((rdt_scanned > MAX_COMMAND_LEN)) && rdt_block "${2:-eval-too-long}"
  return 0
}

rdt_unique_prefix_to() {
  local __up_dest="$1" __up_t="$2" __up_hit="" __up_hits=0 __up_n
  shift 2
  for __up_n in "$@"; do
    if [[ "$__up_n" == "$__up_t" ]]; then
      printf -v "$__up_dest" '%s' "$__up_n"
      return 0
    fi
    if [[ -n "$__up_t" && "$__up_n" == "$__up_t"* ]]; then
      __up_hit="$__up_n"
      __up_hits=$((__up_hits + 1))
    fi
  done
  ((__up_hits == 1)) || __up_hit=""
  printf -v "$__up_dest" '%s' "$__up_hit"
}

rdt_remaining_to() {
  rdt_deadline
  local __rr_a=$((RDT_DEADLINE - (SECONDS - RDT_T0))) __rr_b=$((RDT_DEADLINE_ABS - SECONDS))
  ((__rr_b < __rr_a)) && __rr_a=$__rr_b
  ((__rr_a < 1)) && __rr_a=1
  printf -v "$1" '%s' "$__rr_a"
}

rdt_glob_on() {
  RDT_NG_WAS=0
  shopt -q nullglob && RDT_NG_WAS=1
  shopt -s nullglob
  RDT_NC_ON=0
  if [[ "$TOOL_NAME" == PowerShell || "${COMMAND,,}" == *case*glob* ]] || ((RDT_WIN)); then
    shopt -q nocaseglob || { shopt -s nocaseglob && RDT_NC_ON=1; }
  fi
}

rdt_glob_off() {
  ((RDT_NC_ON == 0)) || shopt -u nocaseglob
  ((RDT_NG_WAS)) || shopt -u nullglob
}
