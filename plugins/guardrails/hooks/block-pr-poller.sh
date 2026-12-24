#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_PR_POLLER_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] || source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-pr-poller PreToolUse open 0 2
# shellcheck source=hook-json.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-bash-parse.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-bash-parse.sh" || exit 70
# shellcheck source=hook-stdin.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-output.sh" || exit 70

hook::buffer_stdin_to INPUT || exit 0

PRP_MIN_INTERVAL=90
PRP_EVENTS=""
PRP_EVENTS_HINT=""
PRP_NO_PREVIEW_HINT=""
PRP_MONITOR_HINT=""

prp::init_events() {
  [[ -n "$PRP_EVENTS" ]] && return 0
  # shellcheck source=gh.sh
  source "$_HOOK_SELF/gh.sh" || exit 70
  PRP_EVENTS="$GH_PR_EVENT_TYPES"
  local listen_cmd="gh event listen --resource <pull request URL> --event $PRP_EVENTS"
  PRP_EVENTS_HINT="wait with \`since=\$(date -u +%Y-%m-%dT%H:%M:%S); while ev=\$($listen_cmd); do [[ -n \"\$ev\" ]] || break; jq -e --arg since \"\$since\" '(.time // \$since) >= \$since' <<<\"\$ev\" >/dev/null && { printf '%s\\n' \"\$ev\"; break; }; done\` (an event older than the listener can arrive first, so skip events whose \`time\` is before it started) and read the checks, labels and review threads after each event; pass the same \`--event\` list on every wait: each different event set opens another subscription, and each account has a limited number"
  PRP_NO_PREVIEW_HINT="If \`gh event listen\` fails with \"not enabled for this account\" (it needs the GitHub Event Streams preview), use \`monitor-poll.sh --until-settled --no-events\` (or for a single non-PR run, \`gh run watch <run-id> --compact --exit-status -i $PRP_MIN_INTERVAL >/dev/null\` followed by \`gh run view <run-id> --json conclusion,jobs\`)."
  PRP_MONITOR_HINT="Watch a pull request with /source-control:pull-request monitor (it reports checks, review threads and the pr-verify verdict, and waits on one fixed event set). Without that skill, $PRP_EVENTS_HINT. $PRP_NO_PREVIEW_HINT"
}

prp::event_set() {
  grep -oE 'com\.github\.[A-Za-z0-9_.]+' <<<"$1" | sort -u | paste -sd, -
}

prp::listen_rewrite_to() {
  local __prp_cmd="$PRP_LISTEN" __prp_head __prp_rest __prp_args __prp_value __prp_new __prp_got __prp_doc
  local __prp_list='com\.github\.[A-Za-z0-9_.]+(,com\.github\.[A-Za-z0-9_.]+)*'
  local __prp_tok_re='(^|[[:space:]])--event([[:space:]]|=)'
  local __prp_meta=$'\'"`\\$#<>(){}' __prp_sepc=$';&|\n'
  local __prp_sep="[$__prp_sepc]" __prp_word="[^$__prp_meta$__prp_sepc]"
  local __prp_head_re="^([^$__prp_meta]*$__prp_sep)?[[:space:]]*gh[[:blank:]]+event[[:blank:]]+listen(([[:blank:]]$__prp_word*)?)[[:blank:]]--event(=|[[:blank:]]+)"
  local __prp_value_re="^('($__prp_list)'|\"($__prp_list)\"|($__prp_list))(([[:blank:]]$__prp_word*)?)($__prp_sep|\$)"
  local __prp_resource_re='[[:blank:]]--resource(=|[[:blank:]]+)[^[:blank:]]*/pull/[0-9]'
  hook::jq_fields "$INPUT" '.hook_event_name' '.tool_name' || return 1
  [[ "${HOOK_JQ_FIELDS[0]-}" == PreToolUse && "${HOOK_JQ_FIELDS[1]-}" == Bash ]] || return 1
  [[ "$PRP_EVENTS" =~ ^$__prp_list$ ]] || return 1
  (($(grep -oE "$__prp_tok_re" <<<"$__prp_cmd" | wc -l) == 1)) || return 1
  (($(grep -oE 'event[[:space:]]+listen' <<<"$__prp_cmd" | wc -l) == 1)) || return 1
  [[ "$__prp_cmd" =~ $__prp_head_re ]] || return 1
  __prp_head="${BASH_REMATCH[0]}"
  __prp_args="${BASH_REMATCH[2]}"
  __prp_rest="${__prp_cmd:${#__prp_head}}"
  [[ "$__prp_rest" =~ $__prp_value_re ]] || return 1
  __prp_value="${BASH_REMATCH[1]}"
  __prp_args+=" ${BASH_REMATCH[8]}"
  [[ "$__prp_args" =~ $__prp_resource_re ]] || return 1
  __prp_new="$__prp_head$PRP_EVENTS${__prp_rest:${#__prp_value}}"
  __prp_got="$(prp::event_set "$__prp_new")"
  [[ "$__prp_got" == "$PRP_WANT" ]] || return 1
  __prp_doc=$(jq -c --arg c "$__prp_new" --arg ctx "guardrails replaced this gh event listen's --event list with the full set the pull-request monitor uses ($PRP_EVENTS); pass that same list on every wait, since each different set opens another subscription." \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", updatedInput: (.tool_input + {command: $c}), additionalContext: $ctx}}' \
    <<<"$INPUT" 2>/dev/null) || return 1
  __prp_doc="${__prp_doc//$'\r'/}"
  [[ -n "$__prp_doc" ]] || return 1
  printf -v "$1" '%s' "$__prp_doc"
}

if [[ "$INPUT" == *"event listen"* && "$INPUT" == */pull/* ]]; then
  prp::init_events
  hook::require jq "PreToolUse" guardrails "$INPUT"
  hook::jq_fields "$INPUT" '.tool_input.command' || exit 0
  PRP_LISTEN="${HOOK_JQ_FIELDS[0]}"
  # shellcheck disable=SC2016  # matches the variable name as literal command text
  if [[ "$PRP_LISTEN" =~ (^|[^[:alnum:]_.-])gh[[:space:]]+event[[:space:]]+listen[[:space:]] && "$PRP_LISTEN" == */pull/* &&
    "$PRP_LISTEN" != *'$GH_PR_EVENT_TYPES'* && "$PRP_LISTEN" != *'${GH_PR_EVENT_TYPES}'* ]]; then
    PRP_GOT="$(prp::event_set "$PRP_LISTEN")"
    PRP_WANT="$(tr ',' '\n' <<<"$PRP_EVENTS" | sort -u | paste -sd, -)"
    if [[ "$PRP_GOT" != "$PRP_WANT" ]]; then
      PRP_LISTEN_REASON="BLOCKED: this gh event listen on a pull request does not pass the full event set, so it sleeps through a check finishing, a hold label clearing or a new push, and each different set opens another subscription. Use /source-control:pull-request monitor, or $PRP_EVENTS_HINT. $PRP_NO_PREVIEW_HINT"
      PRP_DOC=""
      if prp::listen_rewrite_to PRP_DOC; then
        if declare -F run_guards::rewrite >/dev/null; then
          run_guards::rewrite "$PRP_DOC" "$PRP_LISTEN_REASON"
        else
          hook::emit_document "$PRP_DOC"
        fi
      else
        echo "$PRP_LISTEN_REASON" >&2
        exit 2
      fi
    fi
  fi
fi

# Sets PRP_HELP=1 when -h/--help appears before `--`: help never polls.
# shellcheck disable=SC2329  # invoked by prp::segment
prp::args() {
  local word
  PRP_ARGS=()
  PRP_HELP=0
  while (($#)); do
    word="$1"
    shift
    case "$word" in
      --)
        PRP_ARGS+=("$word" "$@")
        return 0
        ;;
      -R | --repo) (($#)) && shift ;;
      --repo=* | -R?*) ;;
      -h | --help) PRP_HELP=1 ;;
      *) PRP_ARGS+=("$word") ;;
    esac
  done
  return 0
}

# shellcheck disable=SC2329  # invoked by hook::bash_parse_segments
prp::segment() {
  [[ -z "$PRP_WATCH_HIT" ]] || return 0
  local -a w=("$@")
  local n=$# i=0 j interval=""
  while ((i < n)) && [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do ((i++)); done
  case "${w[i]-}" in
    echo | printf) return 0 ;;
    *) ;;
  esac
  for (( ; i + 2 < n; i++)); do
    [[ "${w[i]##*[/\\]}" == gh || "${w[i]##*[/\\]}" == gh.exe ]] && break
  done
  ((i + 2 < n)) || return 0
  prp::args "${w[@]:i+1}"
  ((PRP_HELP)) && return 0
  w=("${PRP_ARGS[@]}")
  n=${#w[@]}
  ((n >= 2)) || return 0
  case "${w[0]} ${w[1]}" in
    "pr checks")
      for ((j = 2; j < n; j++)); do
        case "${w[j]}" in
          --) return 0 ;;
          --watch | --watch=1 | --watch=[tT] | --watch=[tT]rue | --watch=TRUE)
            PRP_WATCH_HIT=checks
            return 0
            ;;
          *) ;;
        esac
      done
      ;;
    "run watch")
      for ((j = 2; j < n; j++)); do
        case "${w[j]}" in
          --) break ;;
          -i | --interval) interval="${w[++j]-}" ;;
          --interval=*) interval="${w[j]#--interval=}" ;;
          -i=*) interval="${w[j]#-i=}" ;;
          -i*) interval="${w[j]#-i}" ;;
          *) ;;
        esac
      done
      [[ "$interval" =~ ^[0-9]{1,9}$ ]] && ((10#$interval >= PRP_MIN_INTERVAL)) || PRP_WATCH_HIT=run
      ;;
    *) ;;
  esac
  return 0
}

if [[ "$INPUT" == *gh* && "$INPUT" == *watch* ]]; then
  hook::require jq "PreToolUse" guardrails "$INPUT"
  hook::jq_fields "$INPUT" '.tool_input.command' '.tool_name' || exit 0
  ((HOOK_JQ_FIELDS_NUL)) && exit 0
  PRP_WATCH_HIT=""
  PRP_REPO_RE='([[:space:]]+(-R|--repo)(=|[[:space:]]+)?[^[:space:]]+)*'
  PRP_WATCH_RE="(^|[^[:alnum:]_.-])gh(\\.exe)?${PRP_REPO_RE}[[:space:]]+(pr${PRP_REPO_RE}[[:space:]]+checks|run${PRP_REPO_RE}[[:space:]]+watch)([^[:alnum:]_-]|\$)"
  if [[ "${HOOK_JQ_FIELDS[1]:-Bash}" == Bash || "${HOOK_JQ_FIELDS[1]}" == Monitor ]] &&
    [[ "${HOOK_JQ_FIELDS[0]}" =~ $PRP_WATCH_RE ]]; then
    hook::bash_parse_segments "${HOOK_JQ_FIELDS[0]}" prp::segment
  fi
  if [[ "$PRP_WATCH_HIT" == checks ]]; then
    prp::init_events
    echo "BLOCKED: \`gh pr checks --watch\` re-reads every check every 10 seconds (or every \`-i\` seconds) until they finish, which spends the GitHub API budget, in the foreground or the background. $PRP_MONITOR_HINT" >&2
    exit 2
  fi
  if [[ "$PRP_WATCH_HIT" == run ]]; then
    prp::init_events
    echo "BLOCKED: \`gh run watch\` re-reads the run every 3 seconds unless \`-i\` (\`--interval\`) sets $PRP_MIN_INTERVAL or more, which spends the GitHub API budget (and unredirected output dumps ANSI job-tree redraws into context). To wait on one non-PR run, run \`gh run watch <run-id> --compact --exit-status -i $PRP_MIN_INTERVAL >/dev/null\` in the background and read \`gh run view <run-id> --json conclusion,jobs\` when it ends. To wait on a pull request's checks, use /source-control:pull-request monitor, \`monitor-poll.sh --until-settled --no-events\`, or $PRP_EVENTS_HINT." >&2
    exit 2
  fi
fi

[[ "$INPUT" == *sleep* && "$INPUT" == *gh* ]] || exit 0

hook::require jq "PreToolUse" guardrails "$INPUT"

hook::jq_fields "$INPUT" '.tool_input.command' '.tool_name' || exit 0
((HOOK_JQ_FIELDS_NUL)) && exit 0

PRP_COMMAND="${HOOK_JQ_FIELDS[0]}"
PRP_TOOL="${HOOK_JQ_FIELDS[1]:-}"
[[ "$PRP_TOOL" == Monitor || "$PRP_TOOL" == Bash ]] || exit 0
[[ -n "$PRP_COMMAND" ]] || exit 0
[[ "$PRP_COMMAND" == *monitor-poll.sh* ]] && exit 0

PRP_NL=$'\n'
PRP_B='(^|[^[:alnum:]_.-])'
PRP_E='([^[:alnum:]_-]|$)'
PRP_SLEEP_RE="${PRP_B}sleep[[:space:]]"
PRP_PR_RE="${PRP_B}gh[[:space:]]+pr[[:space:]]+(view|checks|status)${PRP_E}"
PRP_API_RE="${PRP_B}gh[[:space:]]+api${PRP_E}"
PRP_PATH_RE="/pulls${PRP_E}|/actions/artifacts|/check-runs|/commits/[^/[:space:]]+/status|/issues/[^/[:space:]]+/comments"
PRP_WHILE_RE="${PRP_B}(while|until)[[:space:]]"
PRP_ARITH_FOR_RE="${PRP_B}for[[:space:]]*\(\("
PRP_FOR_RE="${PRP_B}for[[:space:]]+[A-Za-z_][A-Za-z0-9_]*[[:space:]]+in[[:space:]]+([^;${PRP_NL}]*)"
PRP_RANGE_RE='\{[^}]*\.\.[^}]*\}'

[[ "$PRP_COMMAND" =~ $PRP_SLEEP_RE ]] || exit 0
[[ "$PRP_COMMAND" =~ $PRP_PR_RE ]] ||
  { [[ "$PRP_COMMAND" =~ $PRP_API_RE ]] && [[ "$PRP_COMMAND" =~ $PRP_PATH_RE ]]; } || exit 0

_prp_strip_heredocs_to() {
  local -n __prp_hd_out="$1"
  local line="" out="" delim="" strip_tabs=0
  local re_hd='(^|[^<])<<(-?)[[:space:]]*['"'"'"]?([A-Za-z_][A-Za-z0-9_]*)['"'"'"]?'
  local re_shell='(^|[;&|[:space:]])(sh|bash|zsh|dash|ksh|mksh)([[:space:]]|$)'
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ -n "$delim" ]]; then
      local cmp="$line"
      ((strip_tabs)) && cmp="${cmp#"${cmp%%[!$'\t']*}"}"
      [[ "$cmp" == "$delim" ]] && delim=""
      continue
    fi
    out+="$line$PRP_NL"
    if [[ "$line" =~ $re_hd ]]; then
      local hd_dash="${BASH_REMATCH[2]}" hd_delim="${BASH_REMATCH[3]}"
      local pre="${line%%<<*}"
      if [[ ! "$pre" =~ $re_shell ]]; then
        [[ "$hd_dash" == "-" ]] && strip_tabs=1 || strip_tabs=0
        delim="$hd_delim"
      fi
    fi
  done <<<"$2"
  __prp_hd_out="$out"
}

_prp_strip_quotes_comments_to() {
  local -n __prp_out="$1"
  local s="$2" i=0 n=${#2} ch prev=" " in_sq=0 in_dq=0 out=""
  while ((i < n)); do
    ch="${s:i:1}"
    if ((in_sq)); then
      if [[ "$ch" == "'" ]]; then
        in_sq=0
        out+="'"
      fi
    elif ((in_dq)); then
      if [[ "$ch" == "\\" && $((i + 1)) -lt n ]]; then
        ((i++))
      elif [[ "$ch" == '"' ]]; then
        in_dq=0
        out+='"'
      elif [[ "$ch" == '$' || "$ch" == '`' ]]; then
        out+="$ch"
      fi
    else
      if [[ "$ch" == "\\" && $((i + 1)) -lt n ]]; then
        out+="$ch${s:i+1:1}"
        ((i++))
        prev="x"
      elif [[ "$ch" == "'" ]]; then
        in_sq=1
        out+="'"
        prev="'"
      elif [[ "$ch" == '"' ]]; then
        in_dq=1
        out+='"'
        prev='"'
      elif [[ "$ch" == '#' && "$prev" =~ [[:space:]\;\&\|\(\{] ]]; then
        while ((i < n)) && [[ "${s:i:1}" != "$PRP_NL" ]]; do
          ((i++))
        done
        ((i < n)) && out+="$PRP_NL"
        prev="$PRP_NL"
      else
        out+="$ch"
        prev="$ch"
      fi
    fi
    ((i++))
  done
  __prp_out="$out"
}

PRP_LOOP=0
PRP_FG_BASH=0
if [[ "$PRP_TOOL" == Bash ]]; then
  hook::jq_fields "$INPUT" '.tool_input.run_in_background // false | tostring' || HOOK_JQ_FIELDS=("")
  [[ "${HOOK_JQ_FIELDS[0]-}" == true ]] || PRP_FG_BASH=1
fi
PRP_SCAN="$PRP_COMMAND"
PRP_FG_SHELL_C=0
PRP_SHELL_C_RE='(^|[;&|[:space:]])(sh|bash|zsh|dash|ksh|mksh)[[:space:]]+-[A-Za-z]*c([[:space:]]|$)'
if ((PRP_FG_BASH)); then
  [[ "$PRP_SCAN" == *'<<'* ]] && _prp_strip_heredocs_to PRP_SCAN "$PRP_SCAN"
  if [[ "$PRP_SCAN" =~ $PRP_SHELL_C_RE ]]; then
    PRP_FG_SHELL_C=1
  else
    _prp_strip_quotes_comments_to PRP_SCAN "$PRP_SCAN"
  fi
fi
PRP_KW_PRE="(^|[;&|(${PRP_NL}])[[:space:]]*((do|then|else|time|!|\\{)[[:space:]]+)*"
PRP_FG_WHILE_RE="${PRP_KW_PRE}(while|until)[[:space:]]"
PRP_DO_RE="(^|[;&|${PRP_NL}[:space:]])do([[:space:];${PRP_NL}]|$)"
PRP_WHILE_READ_RE="${PRP_KW_PRE}while[[:space:]]+([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*read([[:space:]]|\$)"
PRP_COUNT_FOR_RE='(\$\([[:space:]]*seq([[:space:]]|$)|`[[:space:]]*seq([[:space:]]|$)|\{[^}]*\.\.[^}]*\})'
if ((PRP_FG_BASH && ! PRP_FG_SHELL_C)); then
  if [[ "$PRP_SCAN" =~ $PRP_FG_WHILE_RE && "$PRP_SCAN" =~ $PRP_DO_RE ]]; then
    PRP_WHILE_REM="$PRP_SCAN"
    while [[ "$PRP_WHILE_REM" =~ $PRP_WHILE_READ_RE ]]; do
      PRP_WHILE_REM="${PRP_WHILE_REM/"${BASH_REMATCH[0]}"/"${BASH_REMATCH[1]} "}"
    done
    [[ "$PRP_WHILE_REM" =~ $PRP_FG_WHILE_RE ]] && PRP_LOOP=1
  fi
elif [[ "$PRP_SCAN" =~ $PRP_WHILE_RE ]]; then
  PRP_LOOP=1
fi
if ((! PRP_LOOP)); then
  if [[ "$PRP_SCAN" =~ $PRP_ARITH_FOR_RE ]]; then
    PRP_LOOP=1
  else
    PRP_REST="$PRP_SCAN"
    while [[ "$PRP_REST" =~ $PRP_FOR_RE ]]; do
      PRP_LIST="${BASH_REMATCH[2]}"
      if ((PRP_FG_BASH && ! PRP_FG_SHELL_C)); then
        if [[ "$PRP_LIST" =~ $PRP_COUNT_FOR_RE ]]; then
          PRP_LOOP=1
          break
        fi
      elif [[ "$PRP_LIST" == *'$'* || "$PRP_LIST" == *'`'* || "$PRP_LIST" =~ $PRP_RANGE_RE ]]; then
        PRP_LOOP=1
        break
      fi
      PRP_REST="${PRP_REST#*"${BASH_REMATCH[0]}"}"
    done
  fi
fi
((PRP_LOOP)) || exit 0

prp::init_events
echo "BLOCKED: This loop polls a pull request and sleeps between reads, which spends the GitHub API budget. $PRP_MONITOR_HINT" >&2
exit 2
