#!/usr/bin/env bash

set -uo pipefail

_RG_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RG_DIR" == "${BASH_SOURCE[0]}" ]] && _RG_DIR=.
# shellcheck source=abort-boundary.sh
source "$_RG_DIR/abort-boundary.sh"
if [[ "${1-}" == --batch ]]; then
  [[ -d "${2-}" ]] || exit 70
  _RG_BATCH=$2
  shift 2
  # shellcheck source=hook-json.sh
  source "$_RG_DIR/hook-json.sh" || exit 70
  # shellcheck source=hook-path.sh
  source "$_RG_DIR/hook-path.sh" || exit 70
  # shellcheck source=hook-git.sh
  source "$_RG_DIR/hook-git.sh" || exit 70
  # shellcheck source=hook-shell-words.sh
  source "$_RG_DIR/hook-shell-words.sh" || exit 70
  # shellcheck source=hook-bash-parse.sh
  source "$_RG_DIR/hook-bash-parse.sh" || exit 70
  # shellcheck source=hook-stdin.sh
  source "$_RG_DIR/hook-stdin.sh" || exit 70
  # shellcheck source=hook-file-path.sh
  source "$_RG_DIR/hook-file-path.sh" || exit 70
  # shellcheck source=hook-output.sh
  source "$_RG_DIR/hook-output.sh" || exit 70
  # shellcheck source=hook-telemetry.sh
  source "$_RG_DIR/hook-telemetry.sh" || exit 70
  # shellcheck source=hook-git-parse.sh
  source "$_RG_DIR/hook-git-parse.sh" || exit 70
  for ((_RG_I = 1; ; _RG_I++)); do
    [[ -f "$_RG_BATCH/$_RG_I.in" ]] || break
    # shellcheck source=/dev/null  # this script itself; following it would recurse
    (source "$_RG_DIR/${BASH_SOURCE[0]##*/}" "$@") <"$_RG_BATCH/$_RG_I.in" >"$_RG_BATCH/$_RG_I.out"
    printf '%s\n' "$?" >"$_RG_BATCH/$_RG_I.rc"
  done
  exit 0
fi
# PreSkillShellCommand decisions: https://code.claude.com/docs/en/hooks#preskillshellcommand-decision-control
guard::abort_boundary run-guards PreToolUse open 0 2
[[ -z "${EXEC_BASH_VERDICT_FILE-}" && "${1-}" != --closed ]] || guard::abort_boundary run-guards PreToolUse closed 2

case "$_RG_DIR" in
  /* | ?:[/\\]*) HOOK_DIR="$_RG_DIR" ;;
  *) HOOK_DIR="$(cd "$_RG_DIR" && pwd)" ;;
esac

RUN_GUARDS_START=${EPOCHREALTIME:-}
GUARDS=()
LIBS=()
RUN_GUARDS_OPTS=()
RUN_GUARDS_MAX_SUBST=0
RUN_GUARDS_MAX_CMD=0
RUN_GUARDS_REPORT=0
RUN_GUARDS_SEEDED=0
RUN_GUARDS_CLOSED=0
RUN_GUARDS_TIMEOUT_CAP=""
while (($#)); do
  case "$1" in
    --closed)
      RUN_GUARDS_CLOSED=1
      guard::abort_boundary run-guards PreToolUse closed 2
      RUN_GUARDS_OPTS+=("$1")
      shift
      ;;
    --max-substitutions)
      [[ "${2-}" =~ ^[1-9][0-9]*$ ]] || exit 70
      RUN_GUARDS_MAX_SUBST=$2
      RUN_GUARDS_OPTS+=("$1" "$2")
      shift 2
      ;;
    --max-command-len)
      [[ "${2-}" =~ ^[1-9][0-9]*$ ]] || exit 70
      RUN_GUARDS_MAX_CMD=$2
      RUN_GUARDS_OPTS+=("$1" "$2")
      shift 2
      ;;
    --report)
      RUN_GUARDS_REPORT=1
      _GUARD_SAID="${2-}"
      shift 2
      ;;
    --parse-timeout-cap)
      [[ "${2-}" =~ ^[1-9][0-9]*$ ]] || exit 70
      RUN_GUARDS_TIMEOUT_CAP="$2"
      RUN_GUARDS_OPTS+=("$1" "$2")
      shift 2
      ;;
    --bps-seeded)
      RUN_GUARDS_SEEDED=1
      RUN_GUARDS_OPTS+=("$1")
      shift
      ;;
    --lib)
      LIBS+=("$2")
      RUN_GUARDS_OPTS+=("$1" "$2")
      shift 2
      ;;
    *)
      GUARDS+=("$1")
      shift
      ;;
  esac
done

RUN_GUARDS_VERDICT=0
run_guards::verdict() {
  # shellcheck disable=SC2034 # false-positive: checked by hooks.json shell-form rows after sourcing
  RUN_GUARDS_VERDICT=1
  guard::abort_boundary_release
  ((RUN_GUARDS_REPORT)) || [[ -z "${EXEC_BASH_VERDICT_FILE-}" ]] || : >"$EXEC_BASH_VERDICT_FILE"
}

run_guards::guard_enabled() {
  case "${1##*/}" in
    block-body-format-violation.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_BODY_FORMAT_VIOLATION_ENABLED:-true}" == "true" ]] ;;
    block-cd-prefix.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED:-false}" == "true" ]] ;;
    block-convention-violation.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_CONVENTION_GATE_ENABLED:-true}" == "true" ]] ;;
    block-credential-read.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_CREDENTIAL_READ_ENABLED:-false}" != "false" ]] ;;
    block-cross-domain.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_CROSS_DOMAIN_ENABLED:-true}" == "true" ]] ;;
    block-dangerous-git.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ENABLED:-true}" == "true" ]] ;;
    block-exported-msys-pathconv.sh)
      [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_EXPORTED_MSYS_PATHCONV_ENABLED:-true}" == "true" ]] &&
        [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* || "${OSTYPE:-}" == win32 ]]
      ;;
    block-fix-request-post.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_FIX_REQUEST_POST_ENABLED:-true}" != "false" ]] ;;
    block-foreground-wait.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_FOREGROUND_WAIT_ENABLED:-true}" == "true" ]] ;;
    block-github-post-content.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_GITHUB_POST_CONTENT_ENABLED:-true}" == "true" ]] ;;
    block-lane-pr-disable-auto.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_LANE_PR_DISABLE_AUTO_ENABLED:-true}" == "true" ]] ;;
    block-lefthook-content-skip.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED:-true}" == "true" ]] ;;
    block-main-checkout-edit.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_MAIN_CHECKOUT_EDIT_ENABLED:-false}" == "true" ]] ;;
    block-no-verify.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED:-true}" == "true" ]] ;;
    block-noncanonical-commit.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_NONCANONICAL_COMMIT_ENABLED:-true}" == "true" ]] ;;
    block-pr-poller.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_PR_POLLER_ENABLED:-true}" == "true" ]] ;;
    block-remote-exec.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_REMOTE_EXEC_ENABLED:-false}" == "true" ]] ;;
    block-root-delete-target.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_ROOT_DELETE_TARGET_ENABLED:-true}" == "true" ]] ;;
    block-semicolon-chain.sh) [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_SEMICOLON_CHAIN_ENABLED:-false}" == "true" ]] ;;
    block-windows-drive-tmp.sh)
      [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_WINDOWS_DRIVE_TMP_ENABLED:-true}" == "true" ]] &&
        [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* || "${OSTYPE:-}" == win32 ]]
      ;;
    cli-flag-verify.sh) [[ "${CLAUDE_PLUGIN_OPTION_CLI_FLAG_VERIFY_ENABLED:-true}" == "true" ]] ;;
    hardcoded-path-check.sh) [[ "${CLAUDE_PLUGIN_OPTION_HARDCODED_PATH_CHECK_ENABLED:-true}" == "true" ]] ;;
    merge-guard.sh) [[ "${CLAUDE_PLUGIN_OPTION_MERGE_GUARD_ENABLED:-true}" != "false" ]] ;;
    secret-pattern-detection.sh) [[ "${CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_ENABLED:-true}" == "true" ]] ;;
    settings-write-ask.sh) [[ "${CLAUDE_PLUGIN_OPTION_SETTINGS_WRITE_ASK_ENABLED:-true}" != "false" ]] ;;
    skill-reference-verify.sh) [[ "${CLAUDE_PLUGIN_OPTION_SKILL_REFERENCE_VERIFY_ENABLED:-true}" == "true" ]] ;;
    stale-path-verify.sh) [[ "${CLAUDE_PLUGIN_OPTION_STALE_PATH_VERIFY_ENABLED:-true}" == "true" ]] ;;
    warn-plugin-cache-walk.sh) [[ "${CLAUDE_PLUGIN_OPTION_WARN_PLUGIN_CACHE_WALK_ENABLED:-true}" == "true" ]] ;;
    *) return 0 ;;
  esac
}

if ((${#GUARDS[@]})); then
  _rg_active=()
  for _rg_g in "${GUARDS[@]}"; do
    run_guards::guard_enabled "$_rg_g" && _rg_active+=("$_rg_g")
  done
  GUARDS=(${_rg_active[@]+"${_rg_active[@]}"})
  unset _rg_active _rg_g
fi

if ((! ${#GUARDS[@]})); then
  if ((RUN_GUARDS_REPORT)); then
    printf 'RC=0'
    guard::abort_boundary_release
    exit 0
  fi
  run_guards::verdict
  exit 0
fi

# shellcheck source=hook-json.sh
source "$_RG_DIR/hook-json.sh" || exit 70
# shellcheck source=hook-path.sh
source "$_RG_DIR/hook-path.sh" || exit 70
# shellcheck source=hook-git.sh
source "$_RG_DIR/hook-git.sh" || exit 70
# shellcheck source=hook-shell-words.sh
source "$_RG_DIR/hook-shell-words.sh" || exit 70
# shellcheck source=hook-bash-parse.sh
source "$_RG_DIR/hook-bash-parse.sh" || exit 70
# shellcheck source=hook-stdin.sh
source "$_RG_DIR/hook-stdin.sh" || exit 70
# shellcheck source=hook-file-path.sh
source "$_RG_DIR/hook-file-path.sh" || exit 70
# shellcheck source=hook-output.sh
source "$_RG_DIR/hook-output.sh" || exit 70
# shellcheck source=hook-telemetry.sh
source "$_RG_DIR/hook-telemetry.sh" || exit 70
# shellcheck source=hook-git-parse.sh
source "$_RG_DIR/hook-git-parse.sh" || exit 70
# shellcheck source=quoted-text.sh
source "$_RG_DIR/quoted-text.sh" || exit 70
HOOK_BPS_MEMO=1
[[ -n "$RUN_GUARDS_TIMEOUT_CAP" ]] && hook::bps_cap_timeout "$RUN_GUARDS_TIMEOUT_CAP"
unset RUN_GUARDS_TIMEOUT_CAP
hash jq 2>/dev/null

if ((RUN_GUARDS_SEEDED)) && [[ -n "${HOOK_BPS_SEED_KEY+x}" && -n "${HOOK_BPS_SEED_VAL+x}" ]]; then
  HOOK_BPS_MEMO_KEY+=("$HOOK_BPS_SEED_KEY")
  HOOK_BPS_MEMO_MODE+=("")
  HOOK_BPS_MEMO_VAL+=("$HOOK_BPS_SEED_VAL")
fi
unset HOOK_BPS_SEED_KEY HOOK_BPS_SEED_VAL

_RG_PRELOADED=1

RUN_GUARDS_PRIMED=0
declare -A RUN_GUARDS_FIELD=()
PRIME_FILTERS=(
  '.tool_input.command' '.tool_name' '.cwd'
  '.tool_input.file_path' '.tool_input.notebook_path' '.tool_input.path'
  '.tool_input.content' '.tool_input.new_string' '.tool_input.new_source'
)

RUN_GUARDS_INPUT=""
RUN_GUARDS_STDIN_RC=0
hook::buffer_stdin_to RUN_GUARDS_INPUT "${PRIME_FILTERS[@]}" || RUN_GUARDS_STDIN_RC=$?
if ((RUN_GUARDS_STDIN_RC == 1)); then
  run_guards::verdict
  exit 0
fi
if ((RUN_GUARDS_STDIN_RC == 3)); then
  hook::stdin_cut_short_notice "" "guardrails"
  run_guards::verdict
  exit 0
fi

hook::buffer_stdin() {
  ((RUN_GUARDS_STDIN_RC == 0)) || return "$RUN_GUARDS_STDIN_RC"
  printf '%s' "$RUN_GUARDS_INPUT"
}

hook::buffer_stdin_to() {
  local __rg_dest="$1"
  ((RUN_GUARDS_STDIN_RC == 0)) || return "$RUN_GUARDS_STDIN_RC"
  printf -v "$__rg_dest" '%s' "$RUN_GUARDS_INPUT"
}

if ((RUN_GUARDS_STDIN_RC == 0)) &&
  ((${#HOOK_JQ_FIELDS[@]} == ${#PRIME_FILTERS[@]})) &&
  ((HOOK_JQ_FIELDS_NUL == 0)); then
  RUN_GUARDS_PRIMED=1
  for _rg_i in "${!PRIME_FILTERS[@]}"; do
    RUN_GUARDS_FIELD["${PRIME_FILTERS[_rg_i]}"]="${HOOK_JQ_FIELDS[_rg_i]}"
  done
  unset _rg_i
fi

run_guards::count_subst() {
  local t="$1" rest pat
  _rg_subst=0
  for pat in '$(' '<(' '>('; do
    rest=${t//"$pat"/}
    _rg_subst=$((_rg_subst + (${#t} - ${#rest}) / 2))
  done
  rest=${t//'`'/}
  _rg_subst=$((_rg_subst + (${#t} - ${#rest} + 1) / 2))
}

# shellcheck disable=SC1003 # false-positive: a backslash in a pattern is literal text
run_guards::counted_text() {
  local LC_ALL=C rest="$1" out="" m d t re_end ws=1 dq=0 br=0 hd=0 n=0
  local nl=$'\n' tab=$'\t'
  local re_plain='^[^'\''"\`$<#]*' re_dq='^[^"\$`]*' re_sq="^'([^']*)'"
  local re_cmt="^#[^$nl]*" re_base='[/\]([^/\]*)$' re_name='^[a-zA-Z0-9_.+-]*$'
  local w='[a-zA-Z0-9_]'
  local re_hd="^<<(-?)[ $tab]*(($w|'$w*'|\"$w*\"|\\\\$w)+)([ $tab;&|>][^'\"\`\\\$#<()$nl]*)?$nl"
  local re_reparse='(^|[^a-z0-9_.-])(eval|source|bash|sh|zsh|dash|ksh|mksh|wsl|su|runuser|sg|env|flock)([^a-z0-9_-]|$)'
  local re_dot="(^|[^a-z0-9_.-])\\.([ $tab{\`\$]|\$)"
  _rg_counted=$1
  m=${1,,}
  [[ $m == *alias* ]] && return 0
  while [[ -n $rest ]] && ((++n <= 1024)); do
    if ((dq)); then
      [[ $rest =~ $re_dq ]]
      out+=${BASH_REMATCH[0]}
      rest=${rest:${#BASH_REMATCH[0]}}
      case $rest in
        '"'*)
          out+='"'
          rest=${rest:1}
          dq=0
          ;;
        '\'?*)
          out+=${rest:0:2}
          rest=${rest:2}
          ;;
        '$('* | '${'* | '$['*) break ;;
        '$'?*)
          out+='$'
          rest=${rest:1}
          ;;
        *) break ;;
      esac
      continue
    fi
    [[ $rest =~ $re_plain ]]
    m=${BASH_REMATCH[0]}
    if [[ -n $m ]]; then
      out+=$m
      rest=${rest:${#m}}
      [[ $m == *[\[\{]* || $m == *'(('* ]] && br=1
      [[ -n $rest ]] || break
      case ${m: -1} in
        [$' \t\n;&|()>']) ws=1 ;;
        *) ws=0 ;;
      esac
    fi
    case $rest in
      "'"*)
        ((br == 0 && hd == 0)) && [[ $out != *'$' && $rest =~ $re_sq ]] || break
        m=${BASH_REMATCH[1]}
        rest=${rest:$((${#m} + 2))}
        [[ $m =~ $re_base ]] && m=${BASH_REMATCH[1]}
        if [[ $m =~ $re_name ]]; then out+=$m; else out+=' '; fi
        ws=0
        ;;
      '"'*)
        out+='"'
        rest=${rest:1}
        dq=1
        ws=0
        ;;
      '\'?*)
        [[ ${rest:1:1} == "$nl" ]] || ws=0
        out+=${rest:0:2}
        rest=${rest:2}
        ;;
      '\')
        out+=$rest
        rest=""
        ;;
      "\$'"* | "\$\$'"*) break ;;
      '$$'*)
        out+='$$'
        rest=${rest:2}
        ws=0
        ;;
      '$'*)
        out+='$'
        rest=${rest:1}
        ws=0
        ;;
      '<<<'*)
        out+='<<<'
        rest=${rest:3}
        ws=1
        ;;
      '<<'*)
        ((br == 0)) && [[ $out != *['$<>']'('* && $rest =~ $re_hd ]] || break
        m=${BASH_REMATCH[0]}
        d=${BASH_REMATCH[2]//[\'\"\\]/}
        [[ -n $d && $d != "${BASH_REMATCH[2]}" ]] || break
        re_end=$nl
        [[ -n ${BASH_REMATCH[1]} ]] && re_end+="$tab*"
        re_end+=$d$nl
        t=$nl${rest:${#m}}$nl
        [[ $t =~ $re_end ]] || break
        out+=$m
        m=${t%%"${BASH_REMATCH[0]}"*}
        rest=${t:$((${#m} + ${#BASH_REMATCH[0]}))}
        rest=${rest%"$nl"}
        ws=1
        hd=1
        ;;
      '<'*)
        out+='<'
        rest=${rest:1}
        ws=1
        ;;
      '#'*)
        if ((ws)); then
          [[ $rest =~ $re_cmt && ${BASH_REMATCH[0]} != *[\'\"\`]* ]] || break
          out+=${BASH_REMATCH[0]}
          rest=${rest:${#BASH_REMATCH[0]}}
        else
          out+='#'
          rest=${rest:1}
        fi
        ;;
      *) break ;;
    esac
  done
  m=$out$rest
  m=${m//\"/}
  m=${m,,}
  [[ $m =~ $re_reparse || ${m//\\/} =~ $re_reparse || $m =~ $re_dot ]] || _rg_counted=$out$rest
}

RUN_GUARDS_RAW=""
RUN_GUARDS_CAPPED=""
if ((RUN_GUARDS_PRIMED)) && [[ "${RUN_GUARDS_FIELD['.tool_name']-}" == Bash ]]; then
  RUN_GUARDS_RAW="${RUN_GUARDS_FIELD['.tool_input.command']-}"
  hook::bps_user_shell_runs "$RUN_GUARDS_RAW"
  qt::read "$RUN_GUARDS_RAW"
  qt::within_to RUN_GUARDS_CAPPED "${RUN_GUARDS_MAX_CMD:-0}"
fi

run_guards::show_command() {
  local text="$RUN_GUARDS_CAPPED"
  [[ -n "$RUN_GUARDS_RAW" ]] || return 0
  case "$1" in
    block-github-post-content.sh | block-fix-request-post.sh | block-body-format-violation.sh)
      [[ "${QT_VIEW,,}" =~ (^|[^a-z0-9_.-])(gh|curl|gh_[a-z]+_artifact_publish)(\.exe)?([^a-z0-9_-]|$) ]] && text="$RUN_GUARDS_RAW"
      ;;
    block-root-delete-target.sh | block-noncanonical-commit.sh | block-convention-violation.sh) text="$QT_VIEW" ;;
    *) ;;
  esac
  [[ "$text" == "${RUN_GUARDS_FIELD['.tool_input.command']-}" && "$text" == "${HOOK_BPS_ZSH_FOR-}" ]] && return 0
  RUN_GUARDS_FIELD['.tool_input.command']="$text"
  [[ "$text" == "${HOOK_BPS_ZSH_FOR-}" ]] || hook::bps_user_shell_runs "$text"
}

RUN_GUARDS_OVERLONG=0
if ((RUN_GUARDS_STDIN_RC == 0 && (RUN_GUARDS_MAX_SUBST || RUN_GUARDS_MAX_CMD))); then
  if [[ -n "$RUN_GUARDS_RAW" ]]; then
    _rg_text="$QT_SHELL"
  elif ((RUN_GUARDS_PRIMED)); then
    _rg_text="${RUN_GUARDS_FIELD['.tool_input.command']-}"
  else
    _rg_text=$RUN_GUARDS_INPUT
  fi
  ((RUN_GUARDS_MAX_CMD && ${#_rg_text} > RUN_GUARDS_MAX_CMD)) && RUN_GUARDS_OVERLONG=1
fi

if ((RUN_GUARDS_MAX_SUBST && RUN_GUARDS_STDIN_RC == 0)); then
  _rg_data=""
  run_guards::count_subst "$_rg_text"
  if ((_rg_subst > RUN_GUARDS_MAX_SUBST && RUN_GUARDS_PRIMED && ! RUN_GUARDS_OVERLONG)) &&
    [[ "${RUN_GUARDS_FIELD['.tool_name']-}" == Bash && ($_rg_text == *"'"* || $_rg_text == *'<<'*) ]]; then
    run_guards::counted_text "$_rg_text"
    run_guards::count_subst "$_rg_counted"
    unset _rg_counted
  fi
  unset -f run_guards::count_subst run_guards::counted_text
  if ((_rg_subst > RUN_GUARDS_MAX_SUBST)); then
    echo "BLOCKED: $_rg_subst command or process substitutions, over the $RUN_GUARDS_MAX_SUBST the guards can check in time. Split the command, or run the work from a script file." >&2
    if hook::telemetry_enabled; then
      hook::json_str_object_to _rg_data tool "${RUN_GUARDS_FIELD['.tool_name']-}" form "too-many-substitutions" count "$_rg_subst"
      hook::emit_telemetry run-guards PreToolUse blocked "$RUN_GUARDS_START" "$_rg_data" "${CLAUDE_PROJECT_DIR:-}"
    fi
    run_guards::verdict
    exit 2
  fi
  unset _rg_subst _rg_data
fi
unset _rg_text

hook::jq_fields() {
  local input="$1"
  shift
  (($#)) || return 1
  if ((RUN_GUARDS_PRIMED)) && [[ "$input" == "$RUN_GUARDS_INPUT" ]]; then
    local -a out=()
    local filter
    for filter in "$@"; do
      [[ -n "${RUN_GUARDS_FIELD[$filter]+x}" ]] || break
      out+=("${RUN_GUARDS_FIELD[$filter]}")
    done
    if ((${#out[@]} == $#)); then
      HOOK_JQ_FIELDS=("${out[@]}")
      HOOK_JQ_FIELDS_NUL=0
      return 0
    fi
  fi
  hook::jq_fields_uncached "$input" "$@" || return
  if ((RUN_GUARDS_PRIMED && HOOK_JQ_FIELDS_NUL == 0)) && [[ "$input" == "$RUN_GUARDS_INPUT" ]]; then
    local __rg_i=0 __rg_f
    for __rg_f in "$@"; do
      RUN_GUARDS_FIELD["$__rg_f"]="${HOOK_JQ_FIELDS[__rg_i]}"
      __rg_i=$((__rg_i + 1))
    done
  fi
  return 0
}

RUN_GUARDS_RFP_KEY=""
RUN_GUARDS_RFP_RC=""
RUN_GUARDS_RFP_VAL=""
hook::read_file_path_to() {
  local __rg_key="${CLAUDE_PROJECT_DIR-}|${HOOK_READ_FILE_PATH_UNSCOPED:-0}" __rg_val="" __rg_rc=0
  if (($# != 2)) || [[ "$2" != "$RUN_GUARDS_INPUT" ]]; then
    hook::read_file_path_uncached_to "$@"
    return
  fi
  if [[ -z "$RUN_GUARDS_RFP_RC" || "$__rg_key" != "$RUN_GUARDS_RFP_KEY" ]]; then
    hook::read_file_path_uncached_to __rg_val "$2" || __rg_rc=$?
    RUN_GUARDS_RFP_KEY=$__rg_key
    RUN_GUARDS_RFP_RC=$__rg_rc
    RUN_GUARDS_RFP_VAL=$__rg_val
  fi
  ((RUN_GUARDS_RFP_RC == 0)) || return "$RUN_GUARDS_RFP_RC"
  printf -v "$1" '%s' "$RUN_GUARDS_RFP_VAL"
}

RUN_GUARDS_RR_KEY=""
RUN_GUARDS_RR_RC=""
RUN_GUARDS_RR_VAL=""
RUN_GUARDS_RR_UNRESOLVED=""
hook::repo_root_to() {
  local __rg_hint="${2:-.}" __rg_key="$PWD|${2:-.}" __rg_val="" __rg_rc=0
  if [[ -z "$RUN_GUARDS_RR_RC" || "$__rg_key" != "$RUN_GUARDS_RR_KEY" ]]; then
    hook::repo_root_uncached_to __rg_val "$__rg_hint" || __rg_rc=$?
    RUN_GUARDS_RR_KEY=$__rg_key
    RUN_GUARDS_RR_RC=$__rg_rc
    RUN_GUARDS_RR_VAL=$__rg_val
    RUN_GUARDS_RR_UNRESOLVED=$HOOK_REPO_ROOT_UNRESOLVED
  fi
  HOOK_REPO_ROOT_UNRESOLVED=$RUN_GUARDS_RR_UNRESOLVED
  printf -v "$1" '%s' "$RUN_GUARDS_RR_VAL"
  return "$RUN_GUARDS_RR_RC"
}

RUN_GUARDS_BPS_HAVE=0
RUN_GUARDS_BPS_KEY=""
RUN_GUARDS_BPS_DEPTH=0
RUN_GUARDS_BPS_ARGC=()
RUN_GUARDS_BPS_EXTRA=()
RUN_GUARDS_BPS_REDC=()
RUN_GUARDS_BPS_WORDS=()
RUN_GUARDS_BPS_WQ=()
RUN_GUARDS_BPS_WE=()
RUN_GUARDS_BPS_WB=()
RUN_GUARDS_BPS_ROP=()
RUN_GUARDS_BPS_RFD=()
RUN_GUARDS_BPS_RTGT=()
RUN_GUARDS_BPS_RQ=()
RUN_GUARDS_BPS_ROPQ=()
RUN_GUARDS_BPS_HD=()

run_guards::bps_plain_words() {
  local LC_ALL=C __rg_s="$1" __rg_nonprint=$'[^\t -~]' __rg_re __rg_q
  local __rg_re_ws=$'^[ \t]+'
  local __rg_re_sq=$'^\'([^\']*)\'([ \t]+|$)'
  local __rg_re_dq=$'^"([^"\\\\$`!]*)"([ \t]+|$)'
  local __rg_re_plain=$'^([A-Za-z0-9_./:@%+,-]+)([ \t]+|$)'
  __rg_pw=()
  __rg_pw_q=()
  [[ -n "$__rg_s" && "$__rg_s" != *$__rg_nonprint* ]] || return 1
  [[ -z "${HOOK_BPS_WORDS_RE-}" || ! "$__rg_s" =~ $HOOK_BPS_WORDS_RE ]] || return 1
  [[ "$__rg_s" =~ $__rg_re_ws ]] && __rg_s="${__rg_s:${#BASH_REMATCH[0]}}"
  while [[ -n "$__rg_s" ]]; do
    case "$__rg_s" in
      "'"*) __rg_re=$__rg_re_sq __rg_q=2 ;;
      '"'*) __rg_re=$__rg_re_dq __rg_q=2 ;;
      *) __rg_re=$__rg_re_plain __rg_q=0 ;;
    esac
    [[ "$__rg_s" =~ $__rg_re ]] || return 1
    __rg_pw+=("${BASH_REMATCH[1]}")
    __rg_pw_q+=("$__rg_q")
    __rg_s="${__rg_s:${#BASH_REMATCH[0]}}"
  done
  ((${#__rg_pw[@]} > 0)) || return 1
  case "${__rg_pw[0]}" in
    if | then | else | elif | fi | do | done | case | 'esac' | while | until | for | in | select | time | coproc | function | declare | local | export | readonly | typeset | let | .)
      return 1
      ;;
    *) ;;
  esac
  hook::_bps_find_shfmt || return 1
  hash jq 2>/dev/null || return 1
  return 0
}

run_guards::bps_clear_seg() {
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

hook::bash_parse_segments() {
  if ((RUN_GUARDS_BPS_HAVE)) && [[ "$1" == "$RUN_GUARDS_BPS_KEY" ]]; then
    run_guards::bps_replay "$2"
    return 0
  fi
  local -a __rg_pw=() __rg_pw_q=()
  if run_guards::bps_plain_words "$1"; then
    HOOK_BPS_FAIL=""
    run_guards::bps_clear_seg
    HOOK_SEG_WORD_QUOTED=("${__rg_pw_q[@]}")
    HOOK_SEG_WORD_EXPANDS=("${__rg_pw_q[@]/*/0}")
    HOOK_SEG_WORD_BARE_EXP=("${__rg_pw_q[@]/*/0}")
    HOOK_HEREDOC_BODIES=()
    local __rg_depth=$RUN_GUARDS_BPS_DEPTH
    if ((! __rg_depth)); then
      RUN_GUARDS_BPS_KEY=$1
      RUN_GUARDS_BPS_ARGC=("${#__rg_pw[@]}")
      RUN_GUARDS_BPS_EXTRA=(0)
      RUN_GUARDS_BPS_REDC=(0)
      RUN_GUARDS_BPS_WORDS=("${__rg_pw[@]}")
      RUN_GUARDS_BPS_WQ=("${__rg_pw_q[@]}")
      RUN_GUARDS_BPS_WE=("${__rg_pw_q[@]/*/0}")
      RUN_GUARDS_BPS_WB=("${__rg_pw_q[@]/*/0}")
      RUN_GUARDS_BPS_ROP=()
      RUN_GUARDS_BPS_RFD=()
      RUN_GUARDS_BPS_RTGT=()
      RUN_GUARDS_BPS_RQ=()
      RUN_GUARDS_BPS_ROPQ=()
      RUN_GUARDS_BPS_HD=()
      RUN_GUARDS_BPS_HAVE=1
    fi
    RUN_GUARDS_BPS_DEPTH=1
    "$2" "${__rg_pw[@]}"
    RUN_GUARDS_BPS_DEPTH=$__rg_depth
    run_guards::bps_clear_seg
    return 0
  fi
  if ((RUN_GUARDS_BPS_DEPTH)); then
    hook::bash_parse_segments_uncached "$@"
    return
  fi
  local __rg_bps_cb="$2"
  local -a __rg_bps_argc=() __rg_bps_extra=() __rg_bps_redc=() __rg_bps_words=() __rg_bps_wq=() __rg_bps_we=() __rg_bps_wb=()
  local -a __rg_bps_rop=() __rg_bps_rfd=() __rg_bps_rtgt=() __rg_bps_rq=() __rg_bps_ropq=()
  RUN_GUARDS_BPS_DEPTH=1
  hook::bash_parse_segments_uncached "$1" run_guards::bps_record
  RUN_GUARDS_BPS_DEPTH=0
  RUN_GUARDS_BPS_KEY=$1
  RUN_GUARDS_BPS_ARGC=(${__rg_bps_argc[@]+"${__rg_bps_argc[@]}"})
  RUN_GUARDS_BPS_EXTRA=(${__rg_bps_extra[@]+"${__rg_bps_extra[@]}"})
  RUN_GUARDS_BPS_REDC=(${__rg_bps_redc[@]+"${__rg_bps_redc[@]}"})
  RUN_GUARDS_BPS_WORDS=(${__rg_bps_words[@]+"${__rg_bps_words[@]}"})
  RUN_GUARDS_BPS_WQ=(${__rg_bps_wq[@]+"${__rg_bps_wq[@]}"})
  RUN_GUARDS_BPS_WE=(${__rg_bps_we[@]+"${__rg_bps_we[@]}"})
  RUN_GUARDS_BPS_WB=(${__rg_bps_wb[@]+"${__rg_bps_wb[@]}"})
  RUN_GUARDS_BPS_ROP=(${__rg_bps_rop[@]+"${__rg_bps_rop[@]}"})
  RUN_GUARDS_BPS_RFD=(${__rg_bps_rfd[@]+"${__rg_bps_rfd[@]}"})
  RUN_GUARDS_BPS_RTGT=(${__rg_bps_rtgt[@]+"${__rg_bps_rtgt[@]}"})
  RUN_GUARDS_BPS_RQ=(${__rg_bps_rq[@]+"${__rg_bps_rq[@]}"})
  RUN_GUARDS_BPS_ROPQ=(${__rg_bps_ropq[@]+"${__rg_bps_ropq[@]}"})
  RUN_GUARDS_BPS_HD=(${HOOK_HEREDOC_BODIES[@]+"${HOOK_HEREDOC_BODIES[@]}"})
  RUN_GUARDS_BPS_HAVE=1
}

run_guards::bps_record() {
  __rg_bps_argc+=("$#")
  __rg_bps_extra+=("${HOOK_SEG_EXTRA:-0}")
  __rg_bps_redc+=("${#HOOK_SEG_REDIR_OP[@]}")
  __rg_bps_words+=("$@")
  __rg_bps_wq+=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
  __rg_bps_we+=(${HOOK_SEG_WORD_EXPANDS[@]+"${HOOK_SEG_WORD_EXPANDS[@]}"})
  __rg_bps_wb+=(${HOOK_SEG_WORD_BARE_EXP[@]+"${HOOK_SEG_WORD_BARE_EXP[@]}"})
  __rg_bps_rop+=(${HOOK_SEG_REDIR_OP[@]+"${HOOK_SEG_REDIR_OP[@]}"})
  __rg_bps_rfd+=(${HOOK_SEG_REDIR_FD[@]+"${HOOK_SEG_REDIR_FD[@]}"})
  __rg_bps_rtgt+=(${HOOK_SEG_REDIR_TARGET[@]+"${HOOK_SEG_REDIR_TARGET[@]}"})
  __rg_bps_rq+=(${HOOK_SEG_REDIR_QUOTED[@]+"${HOOK_SEG_REDIR_QUOTED[@]}"})
  __rg_bps_ropq+=(${HOOK_SEG_REDIR_OPAQUE[@]+"${HOOK_SEG_REDIR_OPAQUE[@]}"})
  "$__rg_bps_cb" "$@"
}

run_guards::bps_replay() {
  local __rg_cb="$1" __rg_k __rg_a __rg_c __rg_w=0 __rg_r=0
  local __rg_depth=$RUN_GUARDS_BPS_DEPTH
  local -a __rg_argv=()
  RUN_GUARDS_BPS_DEPTH=1
  for ((__rg_k = 0; __rg_k < ${#RUN_GUARDS_BPS_ARGC[@]}; __rg_k++)); do
    __rg_a=${RUN_GUARDS_BPS_ARGC[__rg_k]}
    __rg_c=${RUN_GUARDS_BPS_REDC[__rg_k]}
    HOOK_SEG_EXTRA=${RUN_GUARDS_BPS_EXTRA[__rg_k]:-0}
    __rg_argv=(${RUN_GUARDS_BPS_WORDS[@]+"${RUN_GUARDS_BPS_WORDS[@]:__rg_w:__rg_a}"})
    HOOK_SEG_WORD_QUOTED=(${RUN_GUARDS_BPS_WQ[@]+"${RUN_GUARDS_BPS_WQ[@]:__rg_w:__rg_a}"})
    HOOK_SEG_WORD_EXPANDS=(${RUN_GUARDS_BPS_WE[@]+"${RUN_GUARDS_BPS_WE[@]:__rg_w:__rg_a}"})
    HOOK_SEG_WORD_BARE_EXP=(${RUN_GUARDS_BPS_WB[@]+"${RUN_GUARDS_BPS_WB[@]:__rg_w:__rg_a}"})
    HOOK_SEG_REDIR_OP=(${RUN_GUARDS_BPS_ROP[@]+"${RUN_GUARDS_BPS_ROP[@]:__rg_r:__rg_c}"})
    HOOK_SEG_REDIR_FD=(${RUN_GUARDS_BPS_RFD[@]+"${RUN_GUARDS_BPS_RFD[@]:__rg_r:__rg_c}"})
    HOOK_SEG_REDIR_TARGET=(${RUN_GUARDS_BPS_RTGT[@]+"${RUN_GUARDS_BPS_RTGT[@]:__rg_r:__rg_c}"})
    HOOK_SEG_REDIR_QUOTED=(${RUN_GUARDS_BPS_RQ[@]+"${RUN_GUARDS_BPS_RQ[@]:__rg_r:__rg_c}"})
    HOOK_SEG_REDIR_OPAQUE=(${RUN_GUARDS_BPS_ROPQ[@]+"${RUN_GUARDS_BPS_ROPQ[@]:__rg_r:__rg_c}"})
    __rg_w=$((__rg_w + __rg_a))
    __rg_r=$((__rg_r + __rg_c))
    "$__rg_cb" "${__rg_argv[@]}"
  done
  run_guards::bps_clear_seg
  HOOK_HEREDOC_BODIES=(${RUN_GUARDS_BPS_HD[@]+"${RUN_GUARDS_BPS_HD[@]}"})
  RUN_GUARDS_BPS_DEPTH=$__rg_depth
}

_rg_tool="${RUN_GUARDS_FIELD['.tool_name']-}"
if ((${#LIBS[@]})) && [[ "$_rg_tool" != "Bash" ]]; then
  # shellcheck source=guard-requires.sh
  source "$_RG_DIR/guard-requires.sh"
  for _rg_guard in "${GUARDS[@]}"; do
    guard::require_libs "${_rg_guard##*/}"
  done
  unset _rg_guard
  for _rg_lib in "${LIBS[@]}"; do
    guard::require_lib "$_rg_lib"
  done
  unset _rg_lib
fi
unset _rg_tool

RC=0
OUTS=()
RUN_GUARDS_CUR=-1
RUN_GUARDS_PID=$BASHPID
RUN_GUARDS_T0=""

# shellcheck disable=SC2329 # false-positive: invoked by every guard sourced below
hook::emit_document() {
  OUTS+=("$1")
}

# shellcheck disable=SC2329 # false-positive: invoked by a rewriting guard sourced below
run_guards::rewrite() {
  local __rg_doc
  __rg_doc=$(jq -c --arg r "$2" '. + {_guardrailsRewriteRefusal: $r}' <<<"$1" 2>/dev/null)
  if [[ -z "$__rg_doc" ]]; then
    printf '%s\n' "$2" >&2
    exit 2
  fi
  OUTS+=("${__rg_doc//$'\r'/}")
}

# shellcheck disable=SC2329 # false-positive: invoked by every fail-closed guard sourced below
hook::require_jq_blocking() {
  command -v jq >/dev/null 2>&1 && return 0
  guard::say_once jq "BLOCKED: jq is not on PATH, so guardrails denies every Bash and PowerShell call, and every file write on Windows. Ask the user to install jq (https://jqlang.org/download/)."
  exit 2
}

# shellcheck disable=SC2329 # false-positive: invoked by every guard sourced below
exit() {
  local __rg_rc="${1:-$?}"
  [[ "$BASHPID" == "$RUN_GUARDS_PID" ]] || builtin exit "$__rg_rc"
  ((RUN_GUARDS_CUR >= 0)) || builtin exit "$__rg_rc"
  RUN_GUARDS_EXIT_RC=$__rg_rc
  RUN_GUARDS_EXIT_DEPTH=${#FUNCNAME[@]}
  set -T
  shopt -s extdebug
  trap '[[ ${FUNCNAME[0]-} == run_guards::run_from ]] && { trap - DEBUG; shopt -u extdebug; set +T; RUN_GUARDS_UNWOUND=1; } || return 2' DEBUG
  return 0
}

RUN_GUARDS_EXIT_RC=0
RUN_GUARDS_EXIT_DEPTH=0
RUN_GUARDS_UNWOUND=0

# shellcheck disable=SC2329 # false-positive: invoked through _GAB_CONTINUE by the trap handler
run_guards::guard_died() {
  run_guards::guard_done "$1"
}

run_guards::record() {
  local __rg_rc="$1" __rg_path="${GUARDS[RUN_GUARDS_CUR]}"
  if [[ -n "$_GAB_NAME" ]] && ! guard::_abort_settle "$__rg_rc"; then
    [[ -n "$_GAB_DOC" ]] && OUTS+=("$_GAB_DOC")
    __rg_rc=$_GAB_RC
  fi
  if [[ -n "${RUN_GUARDS_PROFILE:-}" && -n "${EPOCHREALTIME:-}" && -n "$RUN_GUARDS_T0" ]]; then
    local __rg_t1=$EPOCHREALTIME
    printf 'run-guards: %5d ms rc=%d %s\n' "$(((${__rg_t1/./} - ${RUN_GUARDS_T0/./}) / 1000))" "$__rg_rc" "${__rg_path##*/}" >&2
  fi
  run_guards::fold_rc "$__rg_rc"
}

run_guards::fold_rc() {
  local __rg_v="$1"
  if ((__rg_v == 2)); then
    RC=2
  elif ((__rg_v != 0 && RC != 2 && __rg_v > RC)); then
    RC=$__rg_v
  fi
}

RUN_GUARDS_MAX_DEPTH=64

# shellcheck disable=SC2329 # false-positive: invoked by run_guards::guard_died, itself invoked through _GAB_CONTINUE
run_guards::guard_done() {
  run_guards::record "$1"
  ((RUN_GUARDS_OVERLONG && RC == 2)) && run_guards::finish
  local __rg_next=$((RUN_GUARDS_CUR + 1))
  ((__rg_next < ${#GUARDS[@]})) || run_guards::finish
  run_guards::run_rest "$__rg_next"
  run_guards::finish
}

run_guards::run_from() {
  local __rg_i __rg_rc __rg_path
  for ((__rg_i = $1; __rg_i < ${#GUARDS[@]}; __rg_i++)); do
    RUN_GUARDS_CUR=$__rg_i
    case "${GUARDS[__rg_i]}" in
      */*) __rg_path="${GUARDS[__rg_i]}" ;;
      *) __rg_path="$HOOK_DIR/${GUARDS[__rg_i]}" ;;
    esac
    if [[ ! -f "$__rg_path" ]]; then
      echo "run-guards: guard not found: $__rg_path" >&2
      ((RC < 1)) && RC=1
      continue
    fi
    _GAB_NAME=""
    hook::reset_analysis_state
    run_guards::show_command "${GUARDS[__rg_i]##*/}"
    RUN_GUARDS_BPS_DEPTH=0
    RUN_GUARDS_T0=${EPOCHREALTIME:-}
    # shellcheck source=/dev/null
    source "$__rg_path" </dev/null
    __rg_rc=$?
    if ((RUN_GUARDS_UNWOUND)); then
      RUN_GUARDS_UNWOUND=0
      __rg_rc=$RUN_GUARDS_EXIT_RC
    fi
    run_guards::record "$__rg_rc"
    ((RUN_GUARDS_OVERLONG && RC == 2)) && break
    if ((RUN_GUARDS_EXIT_DEPTH > RUN_GUARDS_MAX_DEPTH && __rg_i + 1 < ${#GUARDS[@]})); then
      RUN_GUARDS_EXIT_DEPTH=0
      run_guards::run_rest $((__rg_i + 1))
      break
    fi
    RUN_GUARDS_EXIT_DEPTH=0
  done
  run_guards::finish
}

run_guards::run_rest() {
  local __rg_rest="" __rg_doc
  if ((${#FUNCNAME[@]} > RUN_GUARDS_MAX_DEPTH)); then
    if ((RUN_GUARDS_STDIN_RC == 0 && RUN_GUARDS_PRIMED)); then
      __rg_rest=$("$BASH" "$HOOK_DIR/run-guards.sh" --report "$_GUARD_SAID" \
        ${RUN_GUARDS_OPTS[@]+"${RUN_GUARDS_OPTS[@]}"} "${GUARDS[@]:$1}" <<<"$RUN_GUARDS_INPUT")
    fi
  else
    # shellcheck disable=SC2030 # false-positive: the subshell's own OUTS and RC come back on its stdout
    __rg_rest=$(
      RUN_GUARDS_PID=$BASHPID
      RUN_GUARDS_REPORT=1
      OUTS=()
      RC=0
      # shellcheck source=abort-boundary.sh
      source "$_RG_DIR/abort-boundary.sh"
      run_guards::run_from "$1"
    )
  fi
  while [[ "$__rg_rest" == *$'\x1e'* ]]; do
    __rg_doc=${__rg_rest%%$'\x1e'*}
    __rg_rest=${__rg_rest#*$'\x1e'}
    # shellcheck disable=SC2031 # false-positive: this is the parent's OUTS, fed from the report
    OUTS+=("$__rg_doc")
  done
  if [[ "$__rg_rest" =~ ^RC=([0-9]+)$ ]]; then
    run_guards::fold_rc "${BASH_REMATCH[1]}"
  else
    echo "BLOCKED: guardrails could not finish checking this call: the guards after ${GUARDS[$1 - 1]##*/} reported no verdict. Split the command into simpler steps." >&2
    RC=2
  fi
}

run_guards::emit_one() {
  local why="$1" pick=-1 i doc
  local re_block='"decision"[[:space:]]*:[[:space:]]*"block"'
  local re_deny='"permissionDecision"[[:space:]]*:[[:space:]]*"deny"'
  local re_ask='"permissionDecision"[[:space:]]*:[[:space:]]*"ask"'
  for i in "${!OUTS[@]}"; do
    doc="${OUTS[i]}"
    if [[ "$doc" =~ $re_block || "$doc" =~ $re_deny ]]; then
      pick=$i
      break
    fi
    ((pick < 0)) && [[ "$doc" =~ $re_ask ]] && pick=$i
  done
  ((pick < 0)) && pick=0
  printf '%s\n' "${OUTS[pick]}"
  ((RC == 2)) && return 0
  for i in "${!OUTS[@]}"; do
    ((i == pick)) && continue
    printf 'run-guards: dropped %s: %s\n' "$why" "${OUTS[i]}" >&2
  done
}

run_guards::settle_rewrite() {
  RUN_GUARDS_REWRITE_REFUSAL=""
  local re_key='"_guardrailsRewriteRefusal"[[:space:]]*:'
  local re_decide='"permissionDecision"[[:space:]]*:[[:space:]]*"(deny|ask)"'
  local i doc why n=0 refuse=0
  local -a keep=() refusals=()
  for i in "${!OUTS[@]}"; do
    doc="${OUTS[i]}"
    [[ "$doc" =~ $re_decide ]] && refuse=1
    if [[ "$doc" =~ $re_key ]]; then
      n=$((n + 1))
      why=$(jq -r '._guardrailsRewriteRefusal // empty' <<<"$doc" 2>/dev/null)
      why="${why//$'\r'/}"
      refusals+=("${why:-BLOCKED: guardrails could not apply the correction a guard made to this call.}")
      doc=$(jq -c 'select(.hookSpecificOutput.updatedInput | type == "object") | del(._guardrailsRewriteRefusal)' <<<"$doc" 2>/dev/null)
      doc="${doc//$'\r'/}"
      if [[ -n "$doc" ]]; then OUTS[i]="$doc"; else refuse=1; fi
    else
      keep+=("$doc")
    fi
  done
  ((n)) || return 0
  ((RC != 0 || n != 1)) && refuse=1
  if ((refuse)); then
    printf '%s\n' "${refusals[@]}" >&2
    OUTS=(${keep[@]+"${keep[@]}"})
    RC=2
    return 0
  fi
  RUN_GUARDS_REWRITE_REFUSAL="${refusals[0]}"
}

run_guards::reap_guard_scratch() {
  declare -F _mg_bg_reap >/dev/null || return 0
  _mg_bg_reap
}

run_guards::finish() {
  RUN_GUARDS_CUR=-1
  _GAB_CONTINUE=""
  run_guards::reap_guard_scratch
  if ((RUN_GUARDS_REPORT)); then
    local __rg_doc
    for __rg_doc in ${OUTS[@]+"${OUTS[@]}"}; do
      printf '%s\x1e' "$__rg_doc"
    done
    printf 'RC=%d' "$RC"
    guard::abort_boundary_release
    builtin exit 0
  fi
  run_guards::settle_rewrite
  local __rg_posture=open
  ((RC == 2)) && __rg_posture=closed
  [[ -n "${EXEC_BASH_VERDICT_FILE-}" || "$RUN_GUARDS_CLOSED" == 1 ]] && __rg_posture=closed
  if [[ "$__rg_posture" == closed ]]; then
    guard::abort_boundary run-guards PreToolUse closed 2
  else
    guard::abort_boundary run-guards PreToolUse open 0 2
  fi
  if ((RC == 2 && ${#OUTS[@]})); then
    local __rg_keep=() __rg_d __rg_re_ask='"permissionDecision"[[:space:]]*:[[:space:]]*"ask"'
    for __rg_d in "${OUTS[@]}"; do
      [[ "$__rg_d" =~ $__rg_re_ask ]] || __rg_keep+=("$__rg_d")
    done
    OUTS=(${__rg_keep[@]+"${__rg_keep[@]}"})
  fi
  if ((${#OUTS[@]} == 1)); then
    printf '%s\n' "${OUTS[0]}"
  elif ((${#OUTS[@]} > 1)); then
    if ! command -v jq >/dev/null 2>&1; then
      run_guards::emit_one "without jq"
    else
      local merged
      merged=$(printf '%s\n' "${OUTS[@]}" | jq -cs --arg rw "${RUN_GUARDS_REWRITE_REFUSAL:+1}" '
        (map(.hookSpecificOutput.permissionDecision // empty)) as $d
        | (if any($d[]; . == "deny") then "deny" elif any($d[]; . == "ask") then "ask" else "" end) as $dec
        | { hookSpecificOutput: ({
              hookEventName: (map(.hookSpecificOutput.hookEventName // empty) | .[0] // ""),
              additionalContext: (map(.hookSpecificOutput.additionalContext // empty) | join("\n\n")) }
            + (if $dec == "" then {} else {
                permissionDecision: $dec,
                permissionDecisionReason: (map(select(.hookSpecificOutput.permissionDecision == $dec)
                  | .hookSpecificOutput.permissionDecisionReason // empty) | join("\n\n")) } end)
            + (map(.hookSpecificOutput.updatedInput // empty) as $u
                | if $rw == "1" and ($u | length) == 1 then {updatedInput: $u[0]} else {} end)),
            systemMessage: (map(.systemMessage // empty) | join("\n\n")) }
        | if .systemMessage == "" then del(.systemMessage) else . end
        | if .hookSpecificOutput.additionalContext == "" then del(.hookSpecificOutput.additionalContext) else . end
        | if (.hookSpecificOutput | keys) == ["hookEventName"] then del(.hookSpecificOutput) else . end
        | if . == {} then empty else . end' 2>/dev/null)
      merged="${merged//$'\r'/}"
      if [[ -n "$RUN_GUARDS_REWRITE_REFUSAL" && "$merged" != *'"updatedInput"'* ]]; then
        printf '%s\n' "$RUN_GUARDS_REWRITE_REFUSAL" >&2
        RC=2
      fi
      if [[ -n "$merged" ]]; then
        printf '%s\n' "$merged"
      else
        run_guards::emit_one "(merge failed)"
      fi
    fi
  fi
  if ((RUN_GUARDS_CLOSED && RC != 0 && RC != 2)); then
    printf 'BLOCKED: guardrails aborted (exit %d); refusing this call rather than allowing an unchecked command.\n' "$RC" >&2
    RC=2
  fi
  guard::abort_boundary_release
  run_guards::verdict
  builtin exit "$RC"
}

_GAB_CONTINUE=run_guards::guard_died
run_guards::run_from 0
