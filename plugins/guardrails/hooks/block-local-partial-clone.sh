#!/usr/bin/env bash

set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_LOCAL_PARTIAL_CLONE_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-local-partial-clone PreToolUse open 0 2
# shellcheck source=hook-json.sh
source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-path.sh
source "$_HOOK_SELF/hook-path.sh" || exit 70
# shellcheck source=hook-git.sh
source "$_HOOK_SELF/hook-git.sh" || exit 70
# shellcheck source=hook-shell-words.sh
source "$_HOOK_SELF/hook-shell-words.sh" || exit 70
# shellcheck source=hook-bash-parse.sh
source "$_HOOK_SELF/hook-bash-parse.sh" || exit 70
# shellcheck source=hook-git-parse.sh
source "$_HOOK_SELF/hook-git-parse.sh" || exit 70
# shellcheck source=hook-stdin.sh
source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
source "$_HOOK_SELF/hook-output.sh" || exit 70
# shellcheck source=hook-telemetry.sh
source "$_HOOK_SELF/hook-telemetry.sh" || exit 70

start=${EPOCHREALTIME:-}

hook::buffer_stdin_to INPUT || exit 0

[[ "$INPUT" == *clone* || "$INPUT" == *fetch* ]] || exit 0

hook::require jq "PreToolUse" guardrails "$INPUT"

hook::jq_fields "$INPUT" '.tool_input.command' '.tool_name' '.cwd' || exit 0
((HOOK_JQ_FIELDS_NUL)) && exit 0

LPC_COMMAND="${HOOK_JQ_FIELDS[0]}"
LPC_TOOL="${HOOK_JQ_FIELDS[1]:-Bash}"
LPC_CWD="${HOOK_JQ_FIELDS[2]}"
[[ "$LPC_TOOL" == Bash && -n "$LPC_COMMAND" ]] || exit 0

# shellcheck disable=SC2016  # the backticks are literal text in the reasons
LPC_READ_FIX='to read a file or a setting, use `git -C <repo> show <ref>:<path>` or `git -C <repo> config --get <key>`'

lpc::emit_tel() {
  [[ -n "$start" ]] || return 0
  hook::telemetry_enabled || return 0
  local data subject
  hook::extract_bash_subject_to subject "$LPC_TOOL" "$LPC_COMMAND"
  hook::json_str_object_to data tool "$LPC_TOOL" subject "$subject" form "$2"
  hook::emit_telemetry "block-local-partial-clone" "PreToolUse" "$1" "$start" "$data" "${CLAUDE_PROJECT_DIR:-}"
}

# shellcheck disable=SC2329  # invoked by lpc::segment
lpc::refuse() {
  lpc::emit_tel blocked "$1"
  printf '%s\n' "$2" >&2
  exit 2
}

LPC_CLONE_VALUE_OPTS=(branch bundle-uri config depth filter jobs origin ref-format reference
  reference-if-able revision separate-git-dir server-option shallow-exclude shallow-since template
  upload-pack)
LPC_CLONE_FLAG_OPTS=(also-filter-submodules bare checkout dissociate hardlinks ipv4 ipv6 local mirror
  naked progress quiet recurse-submodules recursive reject-shallow remote-submodules
  shallow-submodules shared single-branch sparse tags verbose)
LPC_FETCH_VALUE_OPTS=(deepen depth filter jobs negotiation-include negotiation-restrict
  negotiation-tip recurse-submodules-default refmap server-option shallow-exclude shallow-since
  submodule-prefix upload-pack)
LPC_FETCH_FLAG_OPTS=(all append atomic auto-gc auto-maintenance dry-run force ipv4 ipv6 keep multiple
  negotiate-only porcelain prefetch progress prune prune-tags quiet recurse-submodules refetch
  set-upstream show-forced-updates stdin tags unshallow update-head-ok update-shallow verbose
  write-commit-graph write-fetch-head)

# git takes an exact option name first, then any unique prefix of one:
# https://git-scm.com/docs/gitcli#_enhanced_option_parser
# shellcheck disable=SC2329  # invoked by lpc::segment
lpc::resolve_long_to() {
  local -n __opt="$1"
  local sub="$2" p="$3" e hit="" hits=0 flags=0
  local -a cand
  __opt=""
  [[ -n "$p" ]] || return 0
  if [[ "$sub" == clone ]]; then
    cand=("${LPC_CLONE_VALUE_OPTS[@]/#/value:}" "${LPC_CLONE_FLAG_OPTS[@]/#/flag:}")
  else
    cand=("${LPC_FETCH_VALUE_OPTS[@]/#/value:}" "${LPC_FETCH_FLAG_OPTS[@]/#/flag:}")
  fi
  for e in "${cand[@]}"; do
    if [[ "${e#*:}" == "$p" ]]; then
      __opt="$e"
      return 0
    fi
    if [[ "${e#*:}" == "$p"* ]]; then
      hit="$e"
      ((hits++))
      [[ "$e" == flag:* ]] && ((flags++))
    fi
  done
  if ((hits == 1)); then
    __opt="$hit"
  elif ((hits > 1 && flags == 0)); then
    __opt=value:
  fi
  return 0
}

# shellcheck disable=SC2329  # invoked by lpc::segment
lpc::cluster_takes_next() {
  local c="${1#-}" letters=oj i
  [[ "$2" == clone ]] && letters=objuc
  for ((i = 0; i < ${#c}; i++)); do
    case "${c:i:1}" in
      ["$letters"]) ((i == ${#c} - 1)) && return 0 || return 1 ;;
      [A-Za-z]) ;;
      *) return 1 ;;
    esac
  done
  return 1
}

# A word with :// is a URL, and [user@]host:path is ssh only when no slash precedes the first
# colon; anything else is a local path: https://git-scm.com/docs/git-clone#_git_urls
# shellcheck disable=SC2329  # invoked by lpc::segment
lpc::is_local_source() {
  local src="$1" sub="$2"
  case "$src" in
    file://*) return 0 ;;
    /* | ./* | ../* | . | .. | '~'*) return 0 ;;
    [A-Za-z]:[\\/]*) return 0 ;;
    *'$'* | *'`'*)
      [[ "${src%%/*}" == *:* ]] && return 1
      [[ "$src" == *[\\/]* ]]
      ;;
    *://*) return 1 ;;
    *)
      [[ "${src%%/*}" == *:* ]] && return 1
      [[ "$sub" == clone || "$src" == */* ]]
      ;;
  esac
}

# shellcheck disable=SC2329  # invoked by lpc::segment
lpc::is_abs() { [[ "$1" == /* || "$1" =~ ^[A-Za-z]:[\\/] ]]; }

# Resolves a literal local source to a path the probe can read; fails on any expansion.
# shellcheck disable=SC2329  # invoked by lpc::segment
lpc::source_path_to() {
  local -n __out="$1"
  local src="$2" base="$3" p
  p="$src"
  if [[ "$p" == file://* ]]; then
    p="${p#file://}"
    [[ "$p" == localhost/* ]] && p="/${p#localhost/}"
  fi
  [[ "$p" == *['$`*?[']* ]] && return 1
  # shellcheck disable=SC2088  # a literal ~/ prefix is matched here, then expanded by hand
  [[ "$p" == '~/'* ]] && p="${HOME:-}/${p#'~/'}"
  if ! lpc::is_abs "$p"; then
    lpc::is_abs "$base" || return 1
    p="$base/$p"
  fi
  hook::normalize_path_to __out "$p"
}

# Prints shallow, partial, or nothing for the repository at $1.
# shellcheck disable=SC2329  # invoked by lpc::segment
lpc::source_state() {
  local p="$1" out
  local -a loc
  if [[ -e "$p/.git" ]]; then
    loc=(-C "$p")
  elif [[ -f "$p/HEAD" && -d "$p/objects" ]]; then
    loc=(--git-dir="$p")
  else
    return 0
  fi
  (
    unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY \
      GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_CEILING_DIRECTORIES
    export GIT_NO_LAZY_FETCH=1
    out=$(hook::git_untrusted "${loc[@]}" rev-parse --is-shallow-repository 2>/dev/null)
    [[ "$out" == true ]] && {
      echo shallow
      exit 0
    }
    hook::git_untrusted "${loc[@]}" config --get extensions.partialclone >/dev/null 2>&1 && {
      echo partial
      exit 0
    }
    out=$(hook::git_untrusted "${loc[@]}" config --type=bool --get-regexp '^remote\..*\.promisor$' 2>/dev/null)
    [[ $'\n'"$out"$'\n' == *' true'$'\n'* ]] && echo partial
    exit 0
  )
}

# shellcheck disable=SC2329  # invoked by hook::bash_parse_segments
lpc::segment() {
  local -a w=()
  local gi sub sub_idx n k x y opt filter=0 src="" base="$LPC_CWD" path state

  if hook::shell_c_operand "$@"; then
    hook::bash_parse_segments "$HOOK_SHELL_C_OPERAND" lpc::segment
    return 0
  fi

  hook::git_invocation "$@" || (($? == 3)) || return 0
  sub="$HOOK_GITINV_SUB"
  [[ "$sub" == clone || "$sub" == fetch ]] || return 0
  gi=$HOOK_GITINV_GI
  sub_idx=$HOOK_GITINV_SUB_IDX
  w=("${HOOK_GITINV_WORDS[@]}")
  n=${#w[@]}

  for ((k = gi + 1; k < sub_idx; k++)); do
    case "${w[k]}" in
      -C)
        ((k++))
        x="${w[k]-}"
        if lpc::is_abs "$x"; then base="$x"; elif [[ -n "$base" ]]; then base="$base/$x"; fi
        ;;
      -c | --config | --config-env | --git-dir | --work-tree | --namespace | --super-prefix | \
        --attr-source | --exec-path) ((k++)) ;;
      *) ;;
    esac
  done

  for ((k = sub_idx + 1; k < n; k++)); do
    x="${w[k]}"
    case "$x" in
      --)
        [[ -z "$src" ]] && src="${w[k + 1]-}"
        break
        ;;
      --no-?*)
        lpc::resolve_long_to opt "$sub" "${x#--no-}"
        [[ "$opt" == *:filter ]] && filter=0
        ;;
      --?*)
        y="${x#--}"
        lpc::resolve_long_to opt "$sub" "${y%%=*}"
        [[ "$opt" == *:filter ]] && filter=1
        [[ "$opt" == value:* && "$x" != *=* ]] && ((k++))
        ;;
      -[A-Za-z]*)
        lpc::cluster_takes_next "$x" "$sub" && ((k++))
        ;;
      -*) ;;
      *) [[ -z "$src" ]] && src="$x" ;;
    esac
  done

  [[ -n "$src" ]] && lpc::is_local_source "$src" "$sub" || return 0
  [[ "$sub" == fetch && "$src" == . && "$filter" == 0 ]] && return 0

  ((filter)) && lpc::refuse filter-local \
    "BLOCKED: git $sub --filter from a local repository ($src) saves nothing, because the objects are already on disk, and when that repository is itself a partial clone its lazy fetches can nest without end and exhaust the host's memory. Instead, $LPC_READ_FIX; to copy the repository, clone it without --filter."

  lpc::source_path_to path "$src" "$base" || return 0
  state=$(lpc::source_state "$path")
  [[ -n "$state" ]] && lpc::refuse "$state-source" \
    "BLOCKED: $src is a $state clone, so a git $sub from it can start lazy fetches that nest without end and exhaust the host's memory. Clone or fetch from its forge URL (https:// or ssh://) instead; $LPC_READ_FIX."
  return 0
}

hook::bash_parse_segments "$LPC_COMMAND" lpc::segment
lpc::emit_tel ok ""
exit 0
