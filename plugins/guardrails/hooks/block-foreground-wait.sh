#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_FOREGROUND_WAIT_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] || source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-foreground-wait PreToolUse open 0 2
# shellcheck source=hook-json.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-bash-parse.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-bash-parse.sh" || exit 70
# shellcheck source=hook-stdin.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-output.sh" || exit 70

hook::buffer_stdin_to INPUT || exit 0

[[ "$INPUT" == *until* || "$INPUT" == *--watch* ||
  ("$INPUT" == */dev/null* && "$INPUT" == *tail* && "$INPUT" == *-f*) ]] || exit 0

hook::require jq "PreToolUse" guardrails "$INPUT"

hook::jq_fields "$INPUT" '.tool_input.command' '.tool_name' || exit 0
((HOOK_JQ_FIELDS_NUL)) && exit 0

FWG_COMMAND="${HOOK_JQ_FIELDS[0]}"
FWG_TOOL="${HOOK_JQ_FIELDS[1]:-Bash}"
[[ -n "$FWG_COMMAND" && ("$FWG_TOOL" == Bash || "$FWG_TOOL" == Monitor) ]] || exit 0

FWG_NULL_RE="tail[[:space:]]+(-f|--follow)[[:space:]]+['\"]?/dev/null"
if [[ "$FWG_COMMAND" =~ $FWG_NULL_RE ]]; then
  FWG_NULL_HIT=0
  FWG_SCRIPTS=()
  # shellcheck disable=SC2329 # false-positive: the parse callback, which hook::bash_parse_segments calls by name
  fwg::follower() {
    while (($#)) && [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do shift; done
    (($# >= 3)) || return 0
    if [[ ${1##*/} == tail && ("$2" == -f || "$2" == --follow) && "$3" == /dev/null && $# == 3 ]]; then
      FWG_NULL_HIT=1
      return 0
    fi
    if [[ ${1##*/} == timeout && "$2" =~ ^[0-9]+[smhd]?$ ]]; then shift 2; fi
    if (($# >= 3)) && [[ ${1##*/} == bash && ("$2" == -c || "$2" == -lc) && "$3" =~ $FWG_NULL_RE ]]; then
      FWG_SCRIPTS+=("$3")
    fi
    return 0
  }
  hook::bash_parse_segments "$FWG_COMMAND" fwg::follower
  for FWG_SCRIPT in ${FWG_SCRIPTS[@]+"${FWG_SCRIPTS[@]}"}; do
    ((FWG_NULL_HIT)) && break
    hook::bash_parse_segments "$FWG_SCRIPT" fwg::follower
  done
  if ((FWG_NULL_HIT)); then
    echo "BLOCKED: Following /dev/null can leave a running process after each timed read. Wait for the task to finish or watch its actual output file. For a timer, use a bounded sleep in a background task instead." >&2
    exit 2
  fi
fi
[[ "$FWG_TOOL" == Bash ]] || exit 0

FWG_NL=$'\n'
FWG_UNTIL_RE="(^|[;&|(){}!]|${FWG_NL}|(^|[^[:alnum:]_.-])(do|then|else|elif|if|while|time))[[:space:]]*until[[:space:]]"
FWG_UNTIL=0
FWG_WATCH=0
[[ "$FWG_COMMAND" =~ $FWG_UNTIL_RE ]] && FWG_UNTIL=1
[[ "$FWG_COMMAND" == *--watch* ]] && FWG_WATCH=1
((FWG_UNTIL || FWG_WATCH)) || exit 0

hook::jq_fields "$INPUT" '.tool_input.run_in_background // false | tostring' || exit 0
[[ "${HOOK_JQ_FIELDS[0]-}" == true ]] && exit 0

FWG_HIT=""
IFS=',' read -ra FWG_RUNNERS <<<"${CLAUDE_PLUGIN_OPTION_BLOCK_FOREGROUND_WAIT_SCRIPT_RUNNERS-npm,pnpm,yarn,bun,npx}"
# shellcheck disable=SC2329 # false-positive: the parse callback, which hook::bash_parse_segments calls by name
fwg::segment() {
  ((FWG_WATCH)) && [[ -z "$FWG_HIT" ]] || return 0
  local -a words=("$@")
  local i=0 n=$# cmd r forwards=0
  while ((i < n)) && [[ "${words[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do ((i++)); done
  ((i < n)) || return 0
  cmd="${words[i]##*/}"
  case "$cmd" in
    echo | printf) return 0 ;;
    *) ;;
  esac
  for r in ${FWG_RUNNERS[@]+"${FWG_RUNNERS[@]}"}; do
    [[ "${r// /}" == "$cmd" ]] && forwards=1
  done
  for ((i++; i < n; i++)); do
    [[ "${HOOK_SEG_WORD_QUOTED[i]-0}" == 0 ]] || continue
    case "${words[i]}" in
      --) ((forwards)) || return 0 ;;
      --watch)
        FWG_HIT=watch
        return 0
        ;;
      *) ;;
    esac
  done
  return 0
}

hook::bash_parse_segments "$FWG_COMMAND" fwg::segment

# shellcheck disable=SC2329 # false-positive: hook::_c_locale calls it by name
fwg::bare_text() {
  local e s t at=0 text="" rest out="" c
  for e in ${HOOK_HEREDOC_BODIES[@]+"${HOOK_HEREDOC_BODIES[@]}"}; do
    s="${e%% *}"
    e="${e#* }"
    t="${e%% *}"
    ((s < at)) && continue
    text+="${FWG_COMMAND:at:s-at}${FWG_NL}"
    at=$t
  done
  rest="$text${FWG_COMMAND:at}"
  local plain_re="^([^\"'#\\\\]*)([\"'#\\\\])(.*)$" dq_re="^([^\"\\\\]*)(\\\\.|\")(.*)$"
  local ansi_re="^([^'\\\\]*)(\\\\.|')(.*)$" cmt_re='[[:space:];&|()]$'
  while [[ "$rest" =~ $plain_re ]]; do
    out+="${BASH_REMATCH[1]}"
    c="${BASH_REMATCH[2]}"
    rest="${BASH_REMATCH[3]}"
    case "$c" in
      "'")
        if [[ "$out" == *'$' ]]; then
          while [[ "$rest" =~ $ansi_re ]]; do
            rest="${BASH_REMATCH[3]}"
            [[ "${BASH_REMATCH[2]}" == "'" ]] && break
          done
        elif [[ "$rest" == *"'"* ]]; then
          rest="${rest#*\'}"
        fi
        out+=Q
        ;;
      '"')
        while [[ "$rest" =~ $dq_re ]]; do
          rest="${BASH_REMATCH[3]}"
          [[ "${BASH_REMATCH[2]}" == '"' ]] && break
        done
        out+=Q
        ;;
      \\)
        rest="${rest:1}"
        out+=Q
        ;;
      '#')
        if [[ -z "$out" || "$out" =~ $cmt_re ]]; then
          if [[ "$rest" == *"$FWG_NL"* ]]; then rest="${rest#*"$FWG_NL"}"; else rest=""; fi
          out+="$FWG_NL"
        else
          out+='#'
        fi
        ;;
      *) ;;
    esac
  done
  FWG_BARE="$out$rest"
}

FWG_BARE=""
if [[ -z "$FWG_HIT" ]] && ((FWG_UNTIL)); then
  hook::_c_locale fwg::bare_text
  [[ "$FWG_BARE" =~ $FWG_UNTIL_RE ]] && FWG_HIT=until
fi
[[ -n "$FWG_HIT" ]] || exit 0

# shellcheck disable=SC2016  # the backticks are literal text in the reason
FWG_WHAT='`until` loop'
FWG_TAIL=" To wait on a background task's output file, put the same loop in a Monitor command and do not start the task again. To wait on a build that has not started, run it in the foreground with a longer Bash timeout. A loop moved into a script file still waits in the foreground."
if [[ "$FWG_HIT" == watch ]]; then
  # shellcheck disable=SC2016
  FWG_WHAT='`--watch` command'
  FWG_TAIL=""
fi
FWG_REASON="BLOCKED: This $FWG_WHAT waits in the foreground. Run it with run_in_background set to true, or as a Monitor command, and read the result when it finishes.$FWG_TAIL"
FWG_GH_RE='(^|[^[:alnum:]_.-])gh(\.exe)?([^[:alnum:]_.-]|$)'
FWG_MPOLL_RE='(^|[^[:alnum:]_.-])monitor-poll\.sh([^[:alnum:]_.-]|$)'
FWG_KEEP=0
if [[ "$FWG_COMMAND" =~ $FWG_GH_RE ]]; then
  FWG_KEEP=1
  FWG_REASON+=" It runs gh, so guardrails does not move it to the background. To wait on a pull request, use /source-control:pull-request monitor: block-pr-poller refuses a sleep loop that polls one in the background or in Monitor."
elif [[ "$FWG_COMMAND" =~ $FWG_MPOLL_RE ]]; then
  FWG_KEEP=1
  FWG_REASON+=" It runs monitor-poll.sh, so guardrails does not move it to the background, where source-control refuses that script without --once. To wait on a pull request, use /source-control:pull-request monitor."
fi

hook::jq_fields "$INPUT" '.hook_event_name' || HOOK_JQ_FIELDS=("")
if [[ "${HOOK_JQ_FIELDS[0]-}" == PreToolUse ]] && ((FWG_KEEP == 0)) &&
  [[ -z "${CLAUDE_CODE_DISABLE_BACKGROUND_TASKS-}" || "${CLAUDE_CODE_DISABLE_BACKGROUND_TASKS}" == 0 ||
    "${CLAUDE_CODE_DISABLE_BACKGROUND_TASKS}" == false ]]; then
  FWG_DOC=$(jq -c --arg ctx "guardrails moved this wait to the background. In the main session its result arrives as a task-complete notice. In a foreground subagent, a background command stops when your run ends and no notice arrives: read its output file, or keep working, before your final answer; do not end the run expecting a notice." \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", updatedInput: (.tool_input + {run_in_background: true}), additionalContext: $ctx}}' \
    <<<"$INPUT" 2>/dev/null)
  FWG_DOC="${FWG_DOC//$'\r'/}"
  if [[ -n "$FWG_DOC" ]]; then
    if declare -F run_guards::rewrite >/dev/null; then
      run_guards::rewrite "$FWG_DOC" "$FWG_REASON"
    else
      hook::emit_document "$FWG_DOC"
    fi
    exit 0
  fi
fi
echo "$FWG_REASON" >&2
exit 2
