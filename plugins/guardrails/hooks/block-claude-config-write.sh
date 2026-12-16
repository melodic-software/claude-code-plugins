#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_SETTINGS_WRITE_ASK_ENABLED:-true}" == "false" ]] && exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-claude-config-write PreToolUse open 0 2
# shellcheck source=hook-json.sh
source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-bash-parse.sh
source "$_HOOK_SELF/hook-bash-parse.sh" || exit 70
# shellcheck source=hook-stdin.sh
source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
source "$_HOOK_SELF/hook-output.sh" || exit 70

hook::buffer_stdin_to INPUT || {
  rc=$?
  ((rc == 2)) && exit 2
  exit 0
}

hook::require_jq_blocking "guardrails-block-claude-config-write" "settings_write_ask_enabled"

jq_rc=0
hook::jq_fields "$INPUT" '.tool_input.command' '.tool_name' '.cwd' || jq_rc=$?
guard::payload_verdict "$jq_rc" || exit $(($? == 3 ? 0 : 2))

BCCW_COMMAND="${HOOK_JQ_FIELDS[0]}"
BCCW_TOOL="${HOOK_JQ_FIELDS[1]:-Bash}"
BCCW_CWD_RAW="${HOOK_JQ_FIELDS[2]:-}"
[[ -n "$BCCW_COMMAND" ]] || exit 0
[[ "$BCCW_TOOL" == Bash || "$BCCW_TOOL" == PowerShell ]] || exit 0
MAX_COMMAND_LEN=16384

bccw::squash_to() {
  local __sq_t="${2,,}"
  __sq_t="${__sq_t//\\//}"
  __sq_t="${__sq_t//[\$\(\)\'\"\{\}\[\],\`+[:space:]]/}"
  printf -v "$1" '%s' "$__sq_t"
}

BCCW_TOKENS='\.claude([^a-z0-9_-]|$)|claude~[0-9]|agent-hooks|plugins/cache|settings(\.local)?\.json|claude_config_dir'
_bccw_u="${CLAUDE_CONFIG_DIR:-}"
_bccw_u="${_bccw_u//\\//}"
_bccw_u="${_bccw_u%/}"
_bccw_u="${_bccw_u##*/}"
_bccw_u="${_bccw_u,,}"
[[ "$_bccw_u" =~ ^[a-z0-9._-]+$ ]] && BCCW_TOKENS+="|${_bccw_u//./\\.}([^a-z0-9_-]|$)"
BCCW_SQUASH=""
bccw::squash_to BCCW_SQUASH "$BCCW_COMMAND"
BCCW_NAMED=0
[[ "$BCCW_SQUASH" =~ $BCCW_TOKENS ]] && BCCW_NAMED=1

BCCW_PLUG='plugins/+(cache(/|$)|marketplaces(/|$)|installed_plugins\.json|known_marketplaces\.json|data/(.*/)?hooks(/|$))'
BCCW_RE_W="(\\.claude|claude_config_dir)[^[:space:]/]*/+(settings(\\.local)?\\.json|hooks(/|$)|$BCCW_PLUG)|agent-hooks"
BCCW_RE_R='(\.claude|claude_config_dir)[^[:space:]/]*(/+plugins(/+(cache|data|marketplaces))?)?/*$|(^|/)\.config/*$'
BCCW_RE_TEXT='\.claude/?(settings|hooks|plugins)|agent-hooks|claude_config_dir'
BCCW_HIT=""
BCCW_SEG_HEREDOC=0
BCCW_CDPATH=0
declare -i BCCW_BRACE=0
declare -A BCCW_VARS=()
declare -A BCCW_LOOP=()
BCCW_BQ=()
BCCW_PQ=()
BCCW_STACK=()
BCCW_FIND_NAMES=()
BCCW_RAW_ABS=""

bccw::hit() { [[ -n "$BCCW_HIT" ]] || BCCW_HIT="$1"; }

bccw::is_abs() { [[ "$1" == /* || "$1" =~ ^[a-zA-Z]:/ ]]; }

bccw::norm_to() {
  local __nm_p="${2//\\//}" __nm_seg __nm_out="" __nm_drive=""
  local -a __nm_parts=() __nm_keep=()
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32) [[ "$__nm_p" =~ ^/([a-zA-Z])(/.*)?$ ]] && __nm_p="${BASH_REMATCH[1],,}:${BASH_REMATCH[2]:-/}" ;;
    *) ;;
  esac
  if [[ "$__nm_p" =~ ^([a-zA-Z]:)(.*)$ ]]; then
    __nm_drive="${BASH_REMATCH[1],,}"
    __nm_p="${BASH_REMATCH[2]}"
  fi
  IFS=/ read -r -a __nm_parts <<<"$__nm_p"
  for __nm_seg in ${__nm_parts[@]+"${__nm_parts[@]}"}; do
    case "$__nm_seg" in
      '' | .) ;;
      ..) ((${#__nm_keep[@]})) && unset '__nm_keep[-1]' ;;
      *) __nm_keep+=("$__nm_seg") ;;
    esac
  done
  __nm_out="$__nm_drive"
  for __nm_seg in ${__nm_keep[@]+"${__nm_keep[@]}"}; do __nm_out+="/$__nm_seg"; done
  [[ -n "$__nm_out" && "$__nm_out" != "$__nm_drive" ]] || __nm_out+=/
  printf -v "$1" '%s' "$__nm_out"
}

bccw::norm_lc_to() {
  local __nl_p
  bccw::norm_to __nl_p "$2"
  printf -v "$1" '%s' "${__nl_p,,}"
}

BCCW_HOME_RAW="${HOME:-${USERPROFILE:-}}"
BCCW_HOME_RAW="${BCCW_HOME_RAW//\\//}"
BCCW_HOME=""
[[ -n "$BCCW_HOME_RAW" ]] && bccw::norm_to BCCW_HOME "$BCCW_HOME_RAW"
BCCW_FILES=()
BCCW_TREES=()
BCCW_DATA=()
for _bccw_u in "${CLAUDE_CONFIG_DIR:-}" "${BCCW_HOME_RAW:+$BCCW_HOME_RAW/.claude}"; do
  [[ -n "$_bccw_u" ]] || continue
  bccw::norm_lc_to _bccw_u "$_bccw_u"
  BCCW_FILES+=("$_bccw_u/settings.json" "$_bccw_u/settings.local.json"
    "$_bccw_u/plugins/installed_plugins.json" "$_bccw_u/plugins/known_marketplaces.json")
  BCCW_TREES+=("$_bccw_u/hooks" "$_bccw_u/plugins/cache" "$_bccw_u/plugins/marketplaces")
  BCCW_DATA+=("$_bccw_u/plugins/data")
done
for _bccw_u in "${XDG_CONFIG_HOME:-}" "${BCCW_HOME_RAW:+$BCCW_HOME_RAW/.config}"; do
  [[ -n "$_bccw_u" ]] || continue
  bccw::norm_lc_to _bccw_u "$_bccw_u"
  BCCW_TREES+=("$_bccw_u/agent-hooks")
done
unset _bccw_u

BCCW_CUR=""
BCCW_CUR_RAW="${BCCW_CWD_RAW//\\//}"
bccw::is_abs "$BCCW_CUR_RAW" && bccw::norm_to BCCW_CUR "$BCCW_CUR_RAW"
BCCW_CWD0="$BCCW_CUR"
BCCW_OLD=""
BCCW_OLD_RAW="?"

BCCW_ROOTS=()
BCCW_ROOTS_RAW=()
BCCW_ROOTS_DONE=0
bccw::project_roots() {
  ((BCCW_ROOTS_DONE)) && return 0
  BCCW_ROOTS_DONE=1
  local r out top common
  if [[ -n "${CLAUDE_PROJECT_DIR:-}" ]]; then
    bccw::norm_to r "$CLAUDE_PROJECT_DIR"
    BCCW_ROOTS_RAW+=("$r")
  fi
  [[ -n "$BCCW_CWD0" ]] && BCCW_ROOTS_RAW+=("$BCCW_CWD0")
  if [[ -n "$BCCW_CWD0" ]] && out=$(git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null \
    -C "$BCCW_CWD_RAW" rev-parse --path-format=absolute --show-toplevel --git-common-dir 2>/dev/null); then
    top="${out%%$'\n'*}"
    common="${out#*$'\n'}"
    common="${common%%$'\n'*}"
    [[ "$common" == */.git ]] && top="${common%/.git}"
    bccw::norm_to r "$top"
    BCCW_ROOTS_RAW+=("$r")
  fi
  for r in ${BCCW_ROOTS_RAW[@]+"${BCCW_ROOTS_RAW[@]}"}; do BCCW_ROOTS+=("${r,,}"); done
}

bccw::entries_to() {
  local -n __en="$1"
  local r f
  bccw::project_roots
  __en=(${BCCW_FILES[@]+"${BCCW_FILES[@]}"} ${BCCW_TREES[@]+"${BCCW_TREES[@]}"})
  for r in "$BCCW_CUR" ${BCCW_ROOTS_RAW[@]+"${BCCW_ROOTS_RAW[@]}"}; do
    [[ -n "$r" ]] || continue
    for f in settings.json settings.local.json; do
      if ((BCCW_NAMED)) || [[ -e "$r/.claude/$f" ]]; then __en+=("${r,,}/.claude/$f"); fi
    done
  done
}

bccw::under() { [[ "$1" == "$2" || "$1" == "$2"/* ]]; }

bccw::protected() {
  local p="${1,,}" r q
  for r in ${BCCW_FILES[@]+"${BCCW_FILES[@]}"}; do [[ "$p" == "$r" ]] && return 0; done
  for r in ${BCCW_TREES[@]+"${BCCW_TREES[@]}"}; do bccw::under "$p" "$r" && return 0; done
  for r in ${BCCW_DATA[@]+"${BCCW_DATA[@]}"}; do
    [[ "$p" == "$r"/* && "/${p#"$r"/}" =~ /hooks(/|$) ]] && return 0
  done
  if [[ "$p" == */.claude/settings.json || "$p" == */.claude/settings.local.json ]]; then
    r="${p%/.claude/*}"
    [[ -n "$BCCW_CUR" && "$r" == "${BCCW_CUR,,}" ]] && return 0
    bccw::project_roots
    for q in ${BCCW_ROOTS[@]+"${BCCW_ROOTS[@]}"}; do [[ "$r" == "$q" ]] && return 0; done
  fi
  return 1
}

bccw::ancestor() {
  local p="${1,,}" r
  local -a all=()
  [[ "$p" == / || "$p" =~ ^[a-z]:/?$ ]] && return 0
  bccw::entries_to all
  for r in "${all[@]}" ${BCCW_DATA[@]+"${BCCW_DATA[@]}"}; do
    [[ "$r" == "$p"/* ]] && return 0
  done
  return 1
}

bccw::path_hit() {
  bccw::protected "$1" && return 0
  [[ "$2" == r ]] && bccw::ancestor "$1"
}

bccw::glob_hit() {
  local e
  local -a all=()
  bccw::entries_to all
  for e in "${all[@]}"; do
    bccw::glob_rel "${1,,}" "$e"
    case "$?" in
      0) return 0 ;;
      1) [[ "$2" == r ]] && return 0 ;;
      2) bccw::is_tree "$e" && return 0 ;;
      *) ;;
    esac
  done
  return 1
}

bccw::is_tree() {
  local t
  for t in ${BCCW_TREES[@]+"${BCCW_TREES[@]}"}; do [[ "$1" == "$t" ]] && return 0; done
  return 1
}

bccw::glob_rel() {
  local -a pp=() ep=()
  local -i i n
  IFS=/ read -r -a pp <<<"${1#/}"
  IFS=/ read -r -a ep <<<"${2#/}"
  n=${#pp[@]}
  ((${#ep[@]} < n)) && n=${#ep[@]}
  for ((i = 0; i < n; i++)); do
    [[ "${ep[i]}" == .* && "${pp[i]}" != .* ]] && return 3
    # shellcheck disable=SC2053  # the pattern component is a glob
    [[ "${ep[i]}" == ${pp[i]} ]] || return 3
  done
  ((${#pp[@]} == ${#ep[@]})) && return 0
  ((${#pp[@]} < ${#ep[@]})) && return 1
  return 2
}

bccw::real_to() {
  local __rl_p="$2" __rl_acc="" __rl_part __rl_out
  local -a __rl_parts=()
  local -i __rl_link=0
  IFS=/ read -r -a __rl_parts <<<"$__rl_p"
  for __rl_part in ${__rl_parts[@]+"${__rl_parts[@]}"}; do
    [[ -n "$__rl_part" ]] || continue
    if [[ -z "$__rl_acc" && "$__rl_part" == [a-zA-Z]: ]]; then __rl_acc="$__rl_part"; else __rl_acc+="/$__rl_part"; fi
    if [[ -L "$__rl_acc" ]]; then
      __rl_link=1
      break
    fi
    [[ -e "$__rl_acc" ]] || break
  done
  ((__rl_link)) || return 1
  if __rl_out=$(realpath -m -- "$__rl_p" 2>/dev/null) && [[ -n "$__rl_out" ]]; then
    bccw::norm_to "$1" "$__rl_out"
    return 0
  fi
  bccw::walk_to "$1" "$__rl_p" || return 2
}

bccw::walk_to() {
  local __wk_cur="" __wk_rest="$2" __wk_part __wk_next __wk_link
  local -a __wk_q=() __wk_lp=()
  local -i __wk_i=0 __wk_hops=0
  if [[ "$__wk_rest" =~ ^([a-zA-Z]:)(.*)$ ]]; then
    __wk_cur="${BASH_REMATCH[1]}"
    __wk_rest="${BASH_REMATCH[2]}"
  fi
  IFS=/ read -r -a __wk_q <<<"$__wk_rest"
  while ((__wk_i < ${#__wk_q[@]})); do
    __wk_part="${__wk_q[__wk_i]}"
    __wk_i+=1
    case "$__wk_part" in
      '' | .) continue ;;
      ..)
        __wk_cur="${__wk_cur%/*}"
        continue
        ;;
      *) ;;
    esac
    __wk_next="$__wk_cur/$__wk_part"
    if [[ -L "$__wk_next" ]]; then
      ((++__wk_hops > 40)) && return 1
      __wk_link=$(readlink -- "$__wk_next") || return 1
      [[ "$__wk_link" == /* ]] && __wk_cur=""
      IFS=/ read -r -a __wk_lp <<<"$__wk_link"
      __wk_q=(${__wk_lp[@]+"${__wk_lp[@]}"} "${__wk_q[@]:__wk_i}")
      __wk_i=0
    else
      __wk_cur="$__wk_next"
    fi
  done
  bccw::norm_to "$1" "${__wk_cur:-/}"
}

bccw::lookup_to() {
  local __lk_v="" __lk_n="${2,,}"
  if [[ -n "${BCCW_VARS[$__lk_n]+x}" ]]; then
    __lk_v="${BCCW_VARS[$__lk_n]}"
  else
    case "$__lk_n" in
      home | env:home | userprofile | env:userprofile) __lk_v="$BCCW_HOME_RAW" ;;
      claude_config_dir | env:claude_config_dir) __lk_v="${CLAUDE_CONFIG_DIR:-}" ;;
      xdg_config_home | env:xdg_config_home) __lk_v="${XDG_CONFIG_HOME:-}" ;;
      claude_project_dir | env:claude_project_dir) __lk_v="${CLAUDE_PROJECT_DIR:-}" ;;
      tmpdir | tmp | temp | runner_temp | env:tmpdir | env:tmp | env:temp) __lk_v="${TMPDIR:-${TMP:-${TEMP:-/tmp}}}" ;;
      pwd | env:pwd) __lk_v="$BCCW_CUR" ;;
      *) ;;
    esac
  fi
  [[ -n "$__lk_v" ]] || return 1
  printf -v "$1" '%s' "$__lk_v"
}

bccw::home_tilde_to() {
  local __ht_w="$2"
  # shellcheck disable=SC2088  # a literal ~ the guard expands by hand
  if [[ -n "$BCCW_HOME_RAW" && ("$__ht_w" == "~" || "$__ht_w" == "~/"*) ]]; then
    __ht_w="$BCCW_HOME_RAW${__ht_w:1}"
  fi
  printf -v "$1" '%s' "$__ht_w"
}

bccw::substitute_to() {
  local __sb_w="${2//\\//}" __sb_n __sb_v __sb_m
  local -i __sb_i=0
  bccw::home_tilde_to __sb_w "$__sb_w"
  while [[ "$__sb_w" =~ \$(\{([eE][nN][vV]:)?([A-Za-z_][A-Za-z0-9_]*)\}|([eE][nN][vV]:)?([A-Za-z_][A-Za-z0-9_]*)) ]] && ((__sb_i++ < 16)); do
    __sb_m="${BASH_REMATCH[0]}"
    if [[ -n "${BASH_REMATCH[3]}" ]]; then
      __sb_n="${BASH_REMATCH[2]}${BASH_REMATCH[3]}"
    else
      __sb_n="${BASH_REMATCH[4]}${BASH_REMATCH[5]}"
    fi
    if ! bccw::lookup_to __sb_v "$__sb_n"; then
      printf -v "$1" '%s' "$__sb_w"
      return 1
    fi
    __sb_v="${__sb_v//\\//}"
    bccw::home_tilde_to __sb_v "$__sb_v"
    __sb_w="${__sb_w/"$__sb_m"/"$__sb_v"}"
  done
  printf -v "$1" '%s' "$__sb_w"
  [[ "$__sb_w" != *['$`(']* && ! "${__sb_w,,}" =~ (^join-path|\[(system\.)?io\.path\]|~[0-9]) ]]
}

bccw::resolve_to() {
  local __rs_w
  if ! bccw::substitute_to __rs_w "$2"; then
    printf -v "$1" '%s' "$__rs_w"
    return 1
  fi
  if ! bccw::is_abs "$__rs_w"; then
    if [[ -z "$BCCW_CUR" ]]; then
      printf -v "$1" '%s' "$BCCW_CUR_RAW/$__rs_w"
      return 1
    fi
    __rs_w="$BCCW_CUR/$__rs_w"
  fi
  BCCW_RAW_ABS="$__rs_w"
  bccw::norm_to "$1" "$__rs_w"
}

bccw::check_target() {
  [[ -z "$BCCW_HIT" ]] || return 0
  [[ "${3-}" == loose && "$1" == *[[:space:]]* ]] && return 0
  local p r pre mid post alt name item
  local -a alts=()
  if [[ "$1" =~ ^(.*)\{([^{}]*,[^{}]*)\}(.*)$ ]] && ((BCCW_BRACE++ < 64)); then
    pre="${BASH_REMATCH[1]}"
    mid="${BASH_REMATCH[2]},"
    post="${BASH_REMATCH[3]}"
    while [[ "$mid" == *,* ]]; do
      alts+=("${mid%%,*}")
      mid="${mid#*,}"
    done
    for alt in "${alts[@]}"; do bccw::check_target "$pre$alt$post" "$2" "${3-}"; done
    return 0
  fi
  for name in "${!BCCW_LOOP[@]}"; do
    [[ "$1" =~ \$\{?$name\}?([^A-Za-z0-9_]|$) ]] || continue
    pre="\${$name}"
    mid="\$$name"
    while IFS= read -r item; do
      alt="${1//"$pre"/"$item"}"
      alt="${alt//"$mid"/"$item"}"
      [[ "$alt" != "$1" ]] && bccw::check_target "$alt" "$2" "${3-}"
    done <<<"${BCCW_LOOP[$name]}"
    return 0
  done
  if bccw::resolve_to p "$1"; then
    if [[ "$p" == *[*?[]* ]]; then
      bccw::glob_hit "$p" "$2" && bccw::hit "$p"
      return 0
    fi
    if bccw::path_hit "$p" "$2"; then
      bccw::hit "$p"
    else
      r=""
      bccw::real_to r "$BCCW_RAW_ABS"
      case "$?" in
        0) bccw::path_hit "$r" "$2" && bccw::hit "$r" ;;
        2) bccw::hit "$p" ;;
        *) ;;
      esac
    fi
  elif [[ "${p,,}" =~ $BCCW_RE_W ]] || [[ "$2" == r && "${p,,}" =~ $BCCW_RE_R ]] ||
    { [[ "${3-}" != loose ]] && ((BCCW_NAMED)); }; then
    bccw::hit "$p"
  fi
  return 0
}

bccw::textcheck() {
  local t r
  bccw::substitute_to t "$1"
  bccw::squash_to t "$t"
  [[ "$t" =~ $BCCW_RE_TEXT ]] && return 0
  for r in ${BCCW_FILES[@]+"${BCCW_FILES[@]}"} ${BCCW_TREES[@]+"${BCCW_TREES[@]}"}; do
    [[ "$t" == *"$r"* ]] && return 0
  done
  return 1
}

bccw::cd() {
  local p prev="$BCCW_CUR" prevraw="$BCCW_CUR_RAW"
  if [[ -z "${1-}" || "$1" == "~" ]]; then
    BCCW_CUR="$BCCW_HOME"
    BCCW_CUR_RAW="$BCCW_HOME"
  elif [[ "$1" == - ]]; then
    BCCW_CUR="$BCCW_OLD"
    BCCW_CUR_RAW="$BCCW_OLD_RAW"
  elif ((BCCW_CDPATH)) && [[ "$1" != /* && "$1" != . && "$1" != .. && "$1" != ./* && "$1" != ../* && "$1" != '~'* && "$1" != '$'* && ! "$1" =~ ^[a-zA-Z]: ]]; then
    BCCW_CUR=""
    BCCW_CUR_RAW="?"
  elif bccw::resolve_to p "$1"; then
    BCCW_CUR="$p"
    BCCW_CUR_RAW="$p"
  else
    BCCW_CUR=""
    BCCW_CUR_RAW="$p"
  fi
  BCCW_OLD="$prev"
  BCCW_OLD_RAW="$prevraw"
}

bccw::pushd() {
  BCCW_STACK+=("$BCCW_CUR"$'\x1f'"$BCCW_CUR_RAW")
  bccw::cd "$1"
}

bccw::popd() {
  local top
  if ((${#BCCW_STACK[@]})); then
    top="${BCCW_STACK[-1]}"
    unset 'BCCW_STACK[-1]'
    BCCW_CUR="${top%%$'\x1f'*}"
    BCCW_CUR_RAW="${top#*$'\x1f'}"
  else
    BCCW_CUR=""
    BCCW_CUR_RAW="?"
  fi
}

# shellcheck source=block-claude-config-write-bash.sh
source "$_HOOK_SELF/block-claude-config-write-bash.sh" || exit 70
# shellcheck source=block-claude-config-write-ps.sh
source "$_HOOK_SELF/block-claude-config-write-ps.sh" || exit 70

if ((${#BCCW_COMMAND} > MAX_COMMAND_LEN)); then
  ((BCCW_NAMED)) && bccw::hit "a command too long to read"
elif [[ "$BCCW_TOOL" == PowerShell ]]; then
  bccw::ps_run "$BCCW_COMMAND"
else
  hook::bash_parse_segments "$BCCW_COMMAND" bccw::segment
fi

_bccw_rounds=0
while [[ -z "$BCCW_HIT" ]] && ((${#BCCW_BQ[@]} + ${#BCCW_PQ[@]})); do
  if ((++_bccw_rounds > 16)); then
    ((BCCW_NAMED)) && bccw::hit "a nested command"
    break
  fi
  if ((${#BCCW_BQ[@]})); then
    _bccw_t="${BCCW_BQ[0]}"
    BCCW_BQ=("${BCCW_BQ[@]:1}")
    if ! hook::bash_parse_segments_shfmt "$_bccw_t" bccw::segment 1; then
      bccw::textcheck "$_bccw_t" && bccw::hit "a nested command"
    fi
  else
    _bccw_t="${BCCW_PQ[0]}"
    BCCW_PQ=("${BCCW_PQ[@]:1}")
    bccw::ps_run "$_bccw_t"
  fi
done

_bccw_esc=""
if [[ -n "$BCCW_HIT" ]]; then
  hook::json_escape_to _bccw_esc "guardrails: this command writes a Claude Code settings file, a deployed hook, or the installed plugin cache, which run or configure code in every future session, so it was refused. Reading them with cat, jq or grep stays allowed. Do not retry it another way. If the target is somewhere else, name it as a literal absolute path. If it is still needed, show the owner the file and the exact change so they can make it themselves."
  hook::emit_document '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"'"$_bccw_esc"'"}}'
fi
exit 0
