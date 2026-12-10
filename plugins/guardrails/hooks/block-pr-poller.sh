#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_PR_POLLER_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-pr-poller PreToolUse open 0 2
# shellcheck source=hook-json.sh
source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-stdin.sh
source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
source "$_HOOK_SELF/hook-output.sh" || exit 70

hook::buffer_stdin_to INPUT || exit 0

PRP_EVENTS="${SOURCE_CONTROL_PR_EVENT_TYPES:-com.github.pull_request.review.submitted.v1,com.github.pull_request.state.changed.v1,com.github.pull_request.head.changed.v1,com.github.pull_request.merge_conflict.v1,com.github.pull_request.check_suite.status.changed.v1}"
PRP_EVENTS_HINT="wait with \`gh event listen --resource <pull request URL> --event $PRP_EVENTS\` and read the checks, labels and review threads after each event; pass the same \`--event\` list on every wait: each different event set opens another subscription, and each account has a limited number"
PRP_NO_PREVIEW_HINT="If \`gh event listen\` fails with \"not enabled for this account\" (it needs the GitHub Event Streams preview), run \`gh run watch <run-id> --exit-status\` in the background instead and read the checks, labels and review threads once when it ends."

if [[ "$INPUT" == *"event listen"* && "$INPUT" == */pull/* ]]; then
  hook::require jq "PreToolUse" guardrails "$INPUT"
  hook::jq_fields "$INPUT" '.tool_input.command' || exit 0
  PRP_LISTEN="${HOOK_JQ_FIELDS[0]}"
  # shellcheck disable=SC2016  # matches the variable name as literal command text
  if [[ "$PRP_LISTEN" =~ (^|[^[:alnum:]_.-])gh[[:space:]]+event[[:space:]]+listen[[:space:]] && "$PRP_LISTEN" == */pull/* &&
    "$PRP_LISTEN" != *'$GH_PR_EVENT_TYPES'* && "$PRP_LISTEN" != *'${GH_PR_EVENT_TYPES}'* ]]; then
    PRP_GOT="$(grep -oE 'com\.github\.[A-Za-z0-9_.]+' <<<"$PRP_LISTEN" | sort -u | paste -sd, -)"
    PRP_WANT="$(tr ',' '\n' <<<"$PRP_EVENTS" | sort -u | paste -sd, -)"
    if [[ "$PRP_GOT" != "$PRP_WANT" ]]; then
      echo "BLOCKED: this gh event listen on a pull request does not pass the full event set, so it sleeps through a check finishing, a hold label clearing or a new push, and each different set opens another subscription. Use /source-control:pull-request monitor, or $PRP_EVENTS_HINT. $PRP_NO_PREVIEW_HINT" >&2
      exit 2
    fi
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

PRP_LOOP=0
if [[ "$PRP_COMMAND" =~ $PRP_WHILE_RE || "$PRP_COMMAND" =~ $PRP_ARITH_FOR_RE ]]; then
  PRP_LOOP=1
else
  PRP_REST="$PRP_COMMAND"
  while [[ "$PRP_REST" =~ $PRP_FOR_RE ]]; do
    PRP_LIST="${BASH_REMATCH[2]}"
    if [[ "$PRP_LIST" == *'$'* || "$PRP_LIST" == *'`'* || "$PRP_LIST" =~ $PRP_RANGE_RE ]]; then
      PRP_LOOP=1
      break
    fi
    PRP_REST="${PRP_REST#*"${BASH_REMATCH[0]}"}"
  done
fi
((PRP_LOOP)) || exit 0

if [[ "$PRP_TOOL" == Bash ]]; then
  hook::jq_fields "$INPUT" '.tool_input.run_in_background' || exit 0
  [[ "${HOOK_JQ_FIELDS[0]-}" == true ]] || exit 0
fi

echo "BLOCKED: This loop polls a pull request and sleeps between reads, which spends the GitHub API budget. Watch a pull request with /source-control:pull-request monitor (it reports checks, review threads and the pr-verify verdict, and waits on one fixed event set). Without that skill, $PRP_EVENTS_HINT. $PRP_NO_PREVIEW_HINT" >&2
exit 2
