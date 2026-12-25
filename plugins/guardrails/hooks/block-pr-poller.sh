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

[[ "$INPUT" == *gh* && "$INPUT" == *watch* ]] || exit 0
hook::require jq "PreToolUse" guardrails "$INPUT"
hook::jq_fields "$INPUT" '.tool_input.command' '.tool_name' || exit 0
((HOOK_JQ_FIELDS_NUL)) && exit 0
PRP_COMMAND="${HOOK_JQ_FIELDS[0]}"
PRP_TOOL="${HOOK_JQ_FIELDS[1]:-Bash}"
[[ "$PRP_TOOL" == Bash || "$PRP_TOOL" == Monitor ]] || exit 0

# shellcheck disable=SC2329 # false-positive: invoked by prp::segment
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

# shellcheck disable=SC2329 # false-positive: the parse callback, which hook::bash_parse_segments calls by name
prp::segment() {
  [[ -z "$PRP_HIT" ]] || return 0
  local -a w=("$@")
  local n=$# i=0 watch=0 interval kind min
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
  case "${w[0]-} ${w[1]-}" in
    "pr checks") kind=checks interval=10 min=10 ;;
    "run watch") kind=run interval=3 min=20 watch=1 ;;
    *) return 0 ;;
  esac
  for ((i = 2; i < n; i++)); do
    case "${w[i]}" in
      --) break ;;
      --watch | --watch=1 | --watch=[tT] | --watch=[tT]rue | --watch=TRUE) watch=1 ;;
      --watch=*) watch=0 ;;
      -i | --interval) interval="${w[++i]-}" ;;
      --interval=*) interval="${w[i]#--interval=}" ;;
      -i=*) interval="${w[i]#-i=}" ;;
      -i*) interval="${w[i]#-i}" ;;
      *) ;;
    esac
  done
  ((watch)) || return 0
  [[ "$interval" =~ ^[1-9][0-9]{0,8}$ ]] && ((interval >= min)) || PRP_HIT=$kind
  return 0
}

PRP_HIT=""
PRP_REPO_RE='([[:space:]]+(-R|--repo)(=|[[:space:]]+)?[^[:space:]]+)*'
PRP_WATCH_RE="(^|[^[:alnum:]_.-])gh(\\.exe)?${PRP_REPO_RE}[[:space:]]+(pr${PRP_REPO_RE}[[:space:]]+checks|run${PRP_REPO_RE}[[:space:]]+watch)([^[:alnum:]_-]|\$)"
[[ "$PRP_COMMAND" =~ $PRP_WATCH_RE ]] || exit 0
hook::bash_parse_segments "$PRP_COMMAND" prp::segment
case "$PRP_HIT" in
  run)
    echo "BLOCKED: \`gh run watch\` reads the run every 3 seconds unless \`-i\` (\`--interval\`) says otherwise, which can use up the GitHub API budget. Add \`-i 20\` or more, as a plain number; \`-i 60\` for a run with many jobs." >&2
    exit 2
    ;;
  checks)
    echo "BLOCKED: this \`gh pr checks --watch\` can read the checks more often than every 10 seconds, which can use up the GitHub API budget. Name \`-i 10\` or more, as a plain number, or leave \`-i\` out." >&2
    exit 2
    ;;
  *) ;;
esac
exit 0
