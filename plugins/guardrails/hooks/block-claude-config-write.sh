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

# Lowercases $2 and drops quoting, splitting and grouping characters, so a name built
# from pieces ('.cl'+'aude', ~/.cl{a,}ude, $(echo ~/.cla)ude) reads whole.
bccw::squash_to() {
  local __sq_t="${2,,}"
  __sq_t="${__sq_t//\\//}"
  __sq_t="${__sq_t//[\$\(\)\'\"\{\}\[\],\`+[:space:]]/}"
  printf -v "$1" '%s' "$__sq_t"
}

BCCW_TOKENS='claude|agent-hooks'
_bccw_u="${CLAUDE_CONFIG_DIR:-}"
_bccw_u="${_bccw_u//\\//}"
_bccw_u="${_bccw_u%/}"
_bccw_u="${_bccw_u##*/}"
_bccw_u="${_bccw_u,,}"
[[ "$_bccw_u" =~ ^[a-z0-9._-]+$ ]] && BCCW_TOKENS+="|${_bccw_u//./\\.}"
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
BCCW_ROOTS_DONE=0
bccw::project_roots() {
  ((BCCW_ROOTS_DONE)) && return 0
  BCCW_ROOTS_DONE=1
  local r out top common
  if [[ -n "${CLAUDE_PROJECT_DIR:-}" ]]; then
    bccw::norm_lc_to r "$CLAUDE_PROJECT_DIR"
    BCCW_ROOTS+=("$r")
  fi
  [[ -n "$BCCW_CWD0" ]] || return 0
  BCCW_ROOTS+=("${BCCW_CWD0,,}")
  out=$(git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null -C "$BCCW_CWD_RAW" \
    rev-parse --path-format=absolute --show-toplevel --git-common-dir 2>/dev/null) || return 0
  top="${out%%$'\n'*}"
  common="${out#*$'\n'}"
  common="${common%%$'\n'*}"
  [[ "$common" == */.git ]] && top="${common%/.git}"
  bccw::norm_lc_to r "$top"
  BCCW_ROOTS+=("$r")
}

# Prints every protected path, lowercased, one per line: files, trees, plugin data
# roots, and the project settings files of the working directory and project roots.
bccw::entries_to() {
  local -n __en="$1"
  local r
  bccw::project_roots
  __en=(${BCCW_FILES[@]+"${BCCW_FILES[@]}"} ${BCCW_TREES[@]+"${BCCW_TREES[@]}"})
  for r in "${BCCW_CUR,,}" ${BCCW_ROOTS[@]+"${BCCW_ROOTS[@]}"}; do
    [[ -n "$r" ]] && __en+=("$r/.claude/settings.json" "$r/.claude/settings.local.json")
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

# A target with *, ? or [ is a pattern: it hits when it can name a protected path,
# a path under a protected tree, or (for a delete) a folder above one.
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

# Matches pattern path $1 against path $2 one component at a time, as the shell expands a
# glob (a * never crosses a /, and a name starting with . needs a pattern starting with .).
# Returns 0 when they match whole, 1 when the pattern matches a folder above $2, 2 when $2
# matches a folder above the pattern, 3 otherwise.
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

# Sets $1 to the path $2 resolves to through any symlink in it; fails when no part is a link.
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
  __rl_out=$(realpath -m -- "$__rl_p" 2>/dev/null) || return 1
  bccw::norm_to "$1" "$__rl_out"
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
  bccw::norm_to "$1" "$__rs_w"
}

# $1 is the word, $2 the kind (w: a write, r: a delete or move, which also hits a folder
# above a protected path), and $3 "loose" for an operand of a command the guard does not
# know: a word with whitespace is text, not a path, and an unresolved one hits only on its own.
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
    elif bccw::real_to r "$p" && bccw::path_hit "$r" "$2"; then
      bccw::hit "$r"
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

# Splits the operands of verb $1 (words $2..) into BCCW_OPS, with -t into BCCW_TDIR,
# a recursive flag into BCCW_REC, -T into BCCW_NOTDIR, and an in-place flag into BCCW_INPLACE.
bccw::split_opts() {
  local verb="$1" valopts="" w c rest
  shift
  local -a a=("$@")
  local -i i n=$# end=0 k
  BCCW_OPS=()
  BCCW_TDIR=""
  BCCW_REC=0
  BCCW_NOTDIR=0
  BCCW_INPLACE=0
  case "$verb" in
    cp | mv | ln) valopts=St ;;
    install) valopts=mogSt ;;
    rsync) valopts=efTB ;;
    scp) valopts=cFiloPS ;;
    sed | gsed) valopts=ef ;;
    perl) valopts=eEIMm ;;
    truncate) valopts=sro ;;
    xargs) valopts=IinPLdEsa ;;
    *) ;;
  esac
  for ((i = 0; i < n; i++)); do
    w="${a[i]}"
    if ((end)) || [[ "$w" == - || "$w" != -* ]]; then
      BCCW_OPS+=("$w")
      continue
    fi
    case "$w" in
      --) end=1 ;;
      --target-directory=*) BCCW_TDIR="${w#*=}" ;;
      --target-directory) BCCW_TDIR="${a[i + 1]-}" && i+=1 ;;
      --no-target-directory) BCCW_NOTDIR=1 ;;
      --recursive | --archive) BCCW_REC=1 ;;
      --in-place | --in-place=*) BCCW_INPLACE=1 ;;
      --suffix | --mode | --owner | --group | --rsh | --exclude | --include | --filter | --chmod | --exclude-from | \
        --include-from | --files-from | --link-dest | --compare-dest | --copy-dest | --backup-dir | --temp-dir | \
        --partial-dir | --log-file | --password-file | --rsync-path | --out-format | --chown | --expression | \
        --file | --size | --reference)
        i+=1
        ;;
      --*) ;;
      *)
        for ((k = 1; k < ${#w}; k++)); do
          c="${w:k:1}"
          rest="${w:k+1}"
          case "$c" in
            r | R | a) BCCW_REC=1 ;;
            T) [[ "$verb" == cp || "$verb" == mv || "$verb" == ln || "$verb" == install ]] && BCCW_NOTDIR=1 ;;
            i)
              BCCW_INPLACE=1
              [[ "$verb" == sed || "$verb" == gsed || "$verb" == perl ]] && break
              ;;
            *) ;;
          esac
          if [[ "$c" == t && "$valopts" == *t* ]]; then
            if [[ -n "$rest" ]]; then BCCW_TDIR="$rest"; else BCCW_TDIR="${a[i + 1]-}" && i+=1; fi
            break
          fi
          if [[ -n "$valopts" && "$valopts" == *"$c"* ]]; then
            [[ -n "$rest" ]] || i+=1
            break
          fi
        done
        ;;
    esac
  done
}

bccw::copy() {
  local verb="$1" dest="" s base
  shift
  bccw::split_opts "$verb" "$@"
  local -a ops=(${BCCW_OPS[@]+"${BCCW_OPS[@]}"}) srcs=()
  local -i n=${#ops[@]} rec=$BCCW_REC
  [[ "$verb" == rsync || "$verb" == mv || "$verb" == scp ]] && rec=1
  if [[ -n "$BCCW_TDIR" ]]; then
    dest="$BCCW_TDIR"
    srcs=(${ops[@]+"${ops[@]}"})
  elif ((n >= 2)); then
    dest="${ops[n - 1]}"
    srcs=("${ops[@]:0:n-1}")
  elif ((n == 1)) && [[ "$verb" == ln ]]; then
    dest=.
    srcs=("${ops[0]}")
  else
    return 0
  fi
  if [[ "$verb" == mv || "$verb" == ln ]]; then
    for s in ${srcs[@]+"${srcs[@]}"}; do bccw::check_target "$s" r; done
  fi
  if ((BCCW_NOTDIR)); then
    if ((rec)); then bccw::check_target "$dest" r; else bccw::check_target "$dest" w; fi
    return 0
  fi
  bccw::check_target "$dest" w
  for s in ${srcs[@]+"${srcs[@]}"}; do
    base="${s//\\//}"
    base="${base%/}"
    base="${base##*/}"
    if [[ "$base" == . || "$base" == *'*'* || "$s" == */ ]]; then
      ((rec)) && bccw::check_target "$dest" r
    elif ((rec)); then
      bccw::check_target "${dest%/}/$base" r
    else
      bccw::check_target "${dest%/}/$base" w
    fi
  done
}

bccw::each_op() {
  local kind="$1" verb="$2" w
  shift 2
  bccw::split_opts "$verb" "$@"
  [[ "$kind" == w && $BCCW_REC == 1 ]] && kind=r
  for w in ${BCCW_OPS[@]+"${BCCW_OPS[@]}"}; do bccw::check_target "$w" "$kind"; done
}

# Any operand of a command the guard does not know is read as a write target; an
# option's attached value (--out=FILE) is too.
bccw::default_ops() {
  local w
  for w in "$@"; do
    case "$w" in
      -*=*) bccw::check_target "${w#*=}" w loose ;;
      -*) ;;
      *) bccw::check_target "$w" w loose ;;
    esac
  done
}

bccw::is_reader() {
  case "$1" in
    cat | tac | nl | less | more | head | tail | jq | yq | gojq | grep | egrep | fgrep | rg | ag | ack | ls | exa | eza | \
      lsd | tree | stat | file | wc | diff | cmp | comm | md5sum | sha1sum | sha224sum | sha256sum | sha384sum | \
      sha512sum | b2sum | cksum | sum | test | '[' | '[[' | ']]' | echo | printf | readlink | realpath | dirname | \
      basename | du | df | od | xxd | hexdump | strings | column | bat | batcat | source | . | which | type | whereis | \
      true | false | : | sleep | date | shellcheck | chezmoi | case | select | let | ')' | '}' | 'fi' | 'done' | 'esac' | \
      get-content | gc | get-childitem | gci | dir | get-item | gi | test-path | select-string | sls | \
      resolve-path | rvpa | split-path | join-path | get-filehash | write-output | write-host | out-host | \
      measure-object | convertfrom-json | convertto-json | get-acl | get-itemproperty | gp | format-list | fl | \
      format-table | ft | select-object | where-object | foreach-object | '%' | '?')
      return 0
      ;;
    *) return 1 ;;
  esac
}

bccw::downloader() {
  local verb="$1" w c
  shift
  local -a a=("$@")
  local -i i k
  for ((i = 0; i < ${#a[@]}; i++)); do
    w="${a[i]}"
    case "$w" in
      --output=* | --output-document=* | --output-file=*) bccw::check_target "${w#*=}" w ;;
      --output | --output-document | --output-file) bccw::check_target "${a[i + 1]-}" w && i+=1 ;;
      --*) ;;
      -?*)
        for ((k = 1; k < ${#w}; k++)); do
          c="${w:k:1}"
          if [[ ("$verb" == curl && "$c" == o) || ("$verb" == wget && ("$c" == O || "$c" == o)) ]]; then
            if ((k + 1 < ${#w})); then bccw::check_target "${w:k+1}" w; else bccw::check_target "${a[i + 1]-}" w && i+=1; fi
            break
          fi
        done
        ;;
      *) ;;
    esac
  done
}

bccw::find() {
  local w p v
  local -a paths=() a=("$@") exec=()
  local -i i n=$# del=0
  for ((i = 0; i < n; i++)); do
    w="${a[i]}"
    [[ "$w" == -* || "$w" == '(' || "$w" == '!' ]] && break
    paths+=("$w")
  done
  ((${#paths[@]})) || paths=(.)
  for (( ; i < n; i++)); do
    case "${a[i]}" in
      -delete) del=1 ;;
      -name | -iname | -path | -ipath | -wholename | -iwholename)
        BCCW_FIND_NAMES+=("${a[i + 1]-}")
        i+=1
        ;;
      -exec | -execdir | -ok | -okdir)
        exec=()
        for ((i++; i < n; i++)); do
          [[ "${a[i]}" == ';' || "${a[i]}" == '+' ]] && break
          exec+=("${a[i]}")
        done
        ((${#exec[@]})) || continue
        v="${exec[0]##*/}"
        v="${v,,}"
        v="${v%.exe}"
        case "$v" in
          cp | install | ln | rsync | scp) [[ "${exec[-1]}" == *'{}'* ]] && del=1 ;;
          *) bccw::is_reader "$v" || del=1 ;;
        esac
        for p in ${paths[@]+"${paths[@]}"}; do
          bccw::check_words "${exec[@]//\{\}/${p%/}/_}"
        done
        ;;
      *) ;;
    esac
  done
  if ((del)); then
    for p in ${paths[@]+"${paths[@]}"}; do bccw::find_root "$p"; done
  fi
  BCCW_FIND_NAMES=()
}

# A find that deletes or rewrites what it finds hits when its root is protected, or when a
# protected path under the root can pass its -name/-path filters (a protected folder always can).
bccw::find_root() {
  local p e pat
  local -a all=()
  if ! bccw::resolve_to p "$1" || [[ "$p" == *[*?[]* ]]; then
    bccw::check_target "$1" r
    return 0
  fi
  if bccw::protected "$p"; then
    bccw::hit "$p"
    return 0
  fi
  p="${p,,}"
  [[ "$p" == / ]] && p=""
  bccw::entries_to all
  for e in "${all[@]}" ${BCCW_DATA[@]+"${BCCW_DATA[@]}"}; do
    [[ "$e" == "$p"/* ]] || continue
    if ((${#BCCW_FIND_NAMES[@]} == 0)) || bccw::is_tree "$e" || [[ " ${BCCW_DATA[*]-} " == *" $e "* ]]; then
      bccw::hit "$e"
      return 0
    fi
    for pat in "${BCCW_FIND_NAMES[@]}"; do
      pat="${pat,,}"
      # shellcheck disable=SC2053  # the find filter is a glob
      if [[ "${e##*/}" == $pat || "$e" == $pat || "$e" == *${pat#.} ]]; then
        bccw::hit "$e"
        return 0
      fi
    done
  done
}

bccw::tar() {
  local w
  local -a a=("$@")
  local -i i x=0
  for ((i = 0; i < ${#a[@]}; i++)); do
    w="${a[i]}"
    case "$w" in
      --extract | --get) x=1 ;;
      --*) ;;
      -*) [[ "$w" == *x* ]] && x=1 ;;
      *) ((i == 0)) && [[ "$w" == *x* ]] && x=1 ;;
    esac
  done
  ((x)) || return 0
  for ((i = 0; i < ${#a[@]}; i++)); do
    case "${a[i]}" in
      -C | --directory) bccw::check_target "${a[i + 1]-}" r ;;
      --directory=*) bccw::check_target "${a[i]#*=}" r ;;
      *) ;;
    esac
  done
}

bccw::git() {
  local w sub=""
  local -a a=("$@") dirs=() ops=()
  local -i i
  for ((i = 0; i < ${#a[@]}; i++)); do
    w="${a[i]}"
    if [[ -z "$sub" ]]; then
      case "$w" in
        -C) dirs+=("${a[i + 1]-}") && i+=1 ;;
        -c | --git-dir | --work-tree | --namespace | --config-env) i+=1 ;;
        --work-tree=* | --git-dir=*) dirs+=("${w#*=}") ;;
        -*) ;;
        *) sub="$w" ;;
      esac
    elif [[ "$w" != -* ]]; then
      ops+=("$w")
    fi
  done
  case "$sub" in
    checkout | switch | restore | reset | pull | merge | rebase | cherry-pick | revert | apply | am | clone | init | \
      worktree | stash | rm | mv | clean | checkout-index | read-tree | sparse-checkout | submodule) ;;
    *) return 0 ;;
  esac
  for w in ${dirs[@]+"${dirs[@]}"}; do bccw::check_target "$w" w; done
  for w in ${ops[@]+"${ops[@]}"}; do bccw::check_target "$w" w; done
}

bccw::claude_cli() {
  local args="${*,,}"
  if [[ " $args " =~ \ plugins?\ (marketplace\ )?(disable|uninstall|remove|rm)\  ||
    " $args " =~ \ config\ (set|add|remove|rm)\  ]]; then
    bccw::hit "a Claude Code plugin or config change"
  fi
}

bccw::interpreter() {
  local verb="$1" w
  shift
  local -a a=("$@")
  local -i i inline=0 script=0
  for ((i = 0; i < ${#a[@]}; i++)); do
    w="${a[i]}"
    if ((inline || script)); then
      bccw::check_target "$w" w loose
      continue
    fi
    case "$w" in
      -c | -e | -E | -r | -p | --eval | --print | eval)
        bccw::textcheck "${a[i + 1]-}" && bccw::hit "inline code"
        i+=1
        inline=1
        ;;
      -m) i+=1 && script=1 ;;
      -*) ;;
      *)
        if [[ "$verb" == awk || "$verb" == gawk || "$verb" == mawk ]]; then
          bccw::textcheck "$w" && bccw::hit "inline code"
          return 0
        fi
        script=1
        ;;
    esac
  done
}

bccw::shell_c() {
  local w
  local -i hasc=0 i
  local -a a=("$@")
  for ((i = 0; i < ${#a[@]}; i++)); do
    w="${a[i]}"
    case "$w" in
      -o | +o | -O | +O) i+=1 ;;
      --*) ;;
      -* | +*) [[ "$w" == *c* ]] && hasc=1 ;;
      *)
        ((hasc)) && BCCW_BQ+=("$w")
        return 0
        ;;
    esac
  done
}

bccw::pwsh_c() {
  local w
  local -i i
  local -a a=("$@")
  for ((i = 0; i < ${#a[@]}; i++)); do
    w="${a[i],,}"
    case "$w" in
      -c | -com* | /c | /command)
        BCCW_PQ+=("${a[*]:i+1}")
        return 0
        ;;
      -e | -ec | -en* | /encodedcommand)
        bccw::hit "an encoded PowerShell command"
        return 0
        ;;
      -file | -f | -fi*) return 0 ;;
      -executionpolicy | -ex* | -ep | -workingdirectory | -wd | -wo* | -windowstyle | -w | -wi* | -outputformat | \
        -of | -o | -ou* | -inputformat | -if | -inp* | -configurationname | -con* | -settingsfile | -se* | \
        -custompipename | -cu* | -psconsolefile | -ps* | -version | -v | -ve*)
        i+=1
        ;;
      -*) ;;
      *)
        BCCW_PQ+=("${a[*]:i}")
        return 0
        ;;
    esac
  done
}

bccw::record_assign() {
  [[ "$1" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || return 1
  local name="${BASH_REMATCH[1],,}" val="${BASH_REMATCH[2]}"
  [[ "$name" == cdpath ]] && BCCW_CDPATH=1
  # shellcheck disable=SC2016  # a literal $( the command assigned
  [[ "$val" == '$(mktemp'* ]] && val="${TMPDIR:-/tmp}/bccw-mktemp"
  BCCW_VARS[$name]="$val"
}

bccw::check_words() {
  [[ -z "$BCCW_HIT" ]] || return 0
  local -a w=("$@")
  local -i i=0 n=$#
  local v x
  while ((i < n)) && bccw::record_assign "${w[i]}"; do i+=1; done
  while ((i < n)); do
    v="${w[i]//\\//}"
    v="${v##*/}"
    v="${v,,}"
    v="${v%.exe}"
    case "$v" in
      sudo | doas)
        for ((i++; i < n; i++)); do
          case "${w[i]}" in
            -u | -g | -C | -D | -h | -p | -r | -t | -T | -U) i+=1 ;;
            -*) ;;
            *) break ;;
          esac
        done
        ;;
      env)
        for ((i++; i < n; i++)); do
          case "${w[i]}" in
            -u | -C | -S | --unset | --chdir | --split-string) i+=1 ;;
            -*) ;;
            *=*) bccw::record_assign "${w[i]}" ;;
            *) break ;;
          esac
        done
        ;;
      nice | ionice)
        for ((i++; i < n; i++)); do
          case "${w[i]}" in
            -n | -c | -p) i+=1 ;;
            -*) ;;
            *) break ;;
          esac
        done
        ;;
      timeout)
        for ((i++; i < n; i++)); do
          case "${w[i]}" in
            -s | -k | --signal | --kill-after) i+=1 ;;
            -*) ;;
            *)
              i+=1
              break
              ;;
          esac
        done
        ;;
      command | builtin | exec | nohup | time | stdbuf | chronic | unbuffer | caffeinate | busybox | toybox)
        for ((i++; i < n; i++)); do [[ "${w[i]}" == -* ]] || break; done
        ;;
      *) break ;;
    esac
  done
  ((i < n)) || return 0
  local -a rest=("${w[@]:i+1}")
  case "$v" in
    cd | chdir | set-location | sl)
      x=""
      for x in ${rest[@]+"${rest[@]}"}; do [[ "$x" == -[LPe] ]] || break; done
      [[ "$x" == -[LPe] ]] && x=""
      bccw::cd "$x"
      ;;
    pushd | push-location) bccw::pushd "${rest[0]-}" ;;
    popd | pop-location) bccw::popd ;;
    for)
      if ((${#rest[@]} >= 2)) && [[ "${rest[1]}" == in ]]; then
        x=""
        for v in "${rest[@]:2}"; do x+="$v"$'\n'; done
        BCCW_LOOP[${rest[0]}]="${x%$'\n'}"
      fi
      ;;
    export | declare | typeset | local | readonly)
      for x in ${rest[@]+"${rest[@]}"}; do bccw::record_assign "$x"; done
      ;;
    cp | mv | install | ln | rsync | scp) bccw::copy "$v" ${rest[@]+"${rest[@]}"} ;;
    tee | truncate | sponge | chmod | chown | chgrp | touch | mkdir) bccw::each_op w "$v" ${rest[@]+"${rest[@]}"} ;;
    rm | rmdir | unlink | shred) bccw::each_op r "$v" ${rest[@]+"${rest[@]}"} ;;
    sed | gsed)
      bccw::split_opts "$v" ${rest[@]+"${rest[@]}"}
      ((BCCW_INPLACE)) && bccw::each_op w "$v" ${rest[@]+"${rest[@]}"}
      for x in ${rest[@]+"${rest[@]}"}; do bccw::textcheck "$x" && [[ "$x" =~ (^|[;[:space:]])w ]] && bccw::hit "$x"; done
      ;;
    sort)
      for ((i = 0; i < ${#rest[@]}; i++)); do
        case "${rest[i]}" in
          -o | --output) bccw::check_target "${rest[i + 1]-}" w ;;
          --output=* | -o?*) x="${rest[i]#--output=}" && bccw::check_target "${x#-o}" w ;;
          *) ;;
        esac
      done
      ;;
    dd)
      for x in ${rest[@]+"${rest[@]}"}; do [[ "$x" == of=* ]] && bccw::check_target "${x#of=}" w; done
      ;;
    curl | wget) bccw::downloader "$v" ${rest[@]+"${rest[@]}"} ;;
    tar | bsdtar) bccw::tar ${rest[@]+"${rest[@]}"} ;;
    unzip)
      for ((i = 0; i < ${#rest[@]}; i++)); do
        [[ "${rest[i]}" == -d ]] && bccw::check_target "${rest[i + 1]-}" r
      done
      ;;
    find) bccw::find ${rest[@]+"${rest[@]}"} ;;
    xargs)
      bccw::split_opts xargs ${rest[@]+"${rest[@]}"}
      ((${#BCCW_OPS[@]})) && bccw::check_words "${BCCW_OPS[@]}"
      ;;
    git) bccw::git ${rest[@]+"${rest[@]}"} ;;
    claude) bccw::claude_cli ${rest[@]+"${rest[@]}"} ;;
    bash | sh | zsh | dash | ksh | mksh) bccw::shell_c ${rest[@]+"${rest[@]}"} ;;
    eval) BCCW_BQ+=("${rest[*]}") ;;
    pwsh | powershell) bccw::pwsh_c ${rest[@]+"${rest[@]}"} ;;
    python* | py | node | nodejs | deno | bun | ruby | perl | php | lua | awk | gawk | mawk | osascript | rscript)
      bccw::interpreter "$v" ${rest[@]+"${rest[@]}"}
      ((BCCW_SEG_HEREDOC)) && bccw::textcheck "$BCCW_COMMAND" && bccw::hit "an inline script"
      if [[ "$v" == perl ]]; then
        bccw::split_opts perl ${rest[@]+"${rest[@]}"}
        ((BCCW_INPLACE)) && bccw::each_op w perl ${rest[@]+"${rest[@]}"}
      fi
      ;;
    *)
      bccw::is_reader "$v" || bccw::default_ops ${rest[@]+"${rest[@]}"}
      ;;
  esac
  return 0
}

# shellcheck disable=SC2329  # invoked by hook::bash_parse_segments
bccw::segment() {
  [[ -z "$BCCW_HIT" ]] || return 0
  local i op tg
  BCCW_SEG_HEREDOC=0
  for ((i = 0; i < ${#HOOK_SEG_REDIR_OP[@]}; i++)); do
    op="${HOOK_SEG_REDIR_OP[i]}"
    tg="${HOOK_SEG_REDIR_TARGET[i]-}"
    [[ "${HOOK_SEG_REDIR_OPAQUE[i]-0}" == 1 ]] && continue
    case "$op" in
      '>' | '>>' | '>|' | '<>') bccw::check_target "$tg" w ;;
      '>&') [[ "$tg" =~ ^([0-9]+|-)$ ]] || bccw::check_target "$tg" w ;;
      '<<' | '<<-' | '<<<') BCCW_SEG_HEREDOC=1 ;;
      *) ;;
    esac
  done
  bccw::check_words "$@"
  return 0
}

# Splits PowerShell text $2 into statements (array named $1), and queues the body
# of each top-level $( ) or ( ) group for its own reading.
bccw::ps_split_to() {
  local -n __st="$1"
  local s="$2" out="" c q="" nx grp=""
  local -i i=0 len=${#s} depth=0
  __st=()
  while ((i < len)); do
    c="${s:i:1}"
    nx="${s:i+1:1}"
    if [[ -n "$q" ]]; then
      out+="$c"
      ((depth)) && grp+="$c"
      if [[ "$q" == '"' && "$c" == '`' ]]; then
        out+="$nx"
        ((depth)) && grp+="$nx"
        i+=2
        continue
      fi
      [[ "$c" == "$q" ]] && q=""
      i+=1
      continue
    fi
    case "$c" in
      "'" | '"')
        q="$c"
        out+="$c"
        ((depth)) && grp+="$c"
        ;;
      '`')
        out+="$c$nx"
        ((depth)) && grp+="$c$nx"
        i+=1
        ;;
      '(')
        ((depth)) && grp+="$c"
        depth+=1
        out+="$c"
        ;;
      ')')
        ((depth)) && depth=$((depth - 1))
        if ((depth == 0)); then
          [[ -n "$grp" ]] && BCCW_PQ+=("$grp")
          grp=""
        else
          grp+="$c"
        fi
        out+="$c"
        ;;
      ';' | '|' | '&' | $'\n' | '{' | '}')
        if ((depth)); then
          grp+="$c"
          out+="$c"
        else
          __st+=("$out")
          out=""
        fi
        ;;
      *)
        out+="$c"
        ((depth)) && grp+="$c"
        ;;
    esac
    i+=1
  done
  __st+=("$out")
}

bccw::ps_tokens_to() {
  local -n __tk="$1"
  local s="$2" tok="" c q="" nx
  local -i i=0 len=${#s} depth=0 have=0
  __tk=()
  while ((i < len)); do
    c="${s:i:1}"
    nx="${s:i+1:1}"
    if [[ -n "$q" ]]; then
      if [[ "$q" == '"' && "$c" == '`' ]]; then
        tok+="$nx"
        i+=2
        continue
      fi
      if [[ "$c" == "$q" ]]; then
        if [[ "$nx" == "$q" ]]; then
          tok+="$c"
          i+=2
          continue
        fi
        q=""
      else
        tok+="$c"
      fi
      i+=1
      continue
    fi
    if ((depth)); then
      tok+="$c"
      [[ "$c" == '(' ]] && depth+=1
      [[ "$c" == ')' ]] && depth=$((depth - 1))
      i+=1
      continue
    fi
    case "$c" in
      "'" | '"')
        q="$c"
        have=1
        ;;
      '`')
        tok+="$nx"
        have=1
        i+=1
        ;;
      '(')
        tok+="$c"
        have=1
        depth+=1
        ;;
      '>')
        if ((have)) && [[ "$tok" =~ ^[0-9*]$ ]]; then tok="" have=0; fi
        ((have)) && __tk+=("$tok")
        tok="" have=0
        [[ "$nx" == '>' ]] && i+=1
        __tk+=($'\x01>')
        ;;
      ' ' | $'\t' | $'\r')
        ((have)) && __tk+=("$tok")
        tok="" have=0
        ;;
      *)
        tok+="$c"
        have=1
        ;;
    esac
    i+=1
  done
  ((have)) && __tk+=("$tok")
}

# Reads cmdlet arguments into BCCW_PS_PATH (path parameter values), BCCW_PS_POS
# (positionals), BCCW_PS_DEST, BCCW_PS_NAME, BCCW_PS_TARGET, BCCW_PS_TYPE and BCCW_PS_REC.
bccw::ps_args() {
  local w name val
  local -a a=("$@")
  local -i i n=$# attached
  BCCW_PS_PATH=()
  BCCW_PS_POS=()
  BCCW_PS_DEST=""
  BCCW_PS_NAME=""
  BCCW_PS_CMD=""
  BCCW_PS_TARGET=""
  BCCW_PS_TYPE=""
  BCCW_PS_REC=0
  for ((i = 0; i < n; i++)); do
    w="${a[i]}"
    if [[ ! "$w" =~ ^-[A-Za-z] ]]; then
      BCCW_PS_POS+=("$w")
      continue
    fi
    name="${w,,}"
    val=""
    attached=0
    if [[ "$name" == *:* ]]; then
      val="${w#*:}"
      name="${name%%:*}"
      attached=1
    fi
    case "$name" in
      -path | -pa | -pat | -literalpath | -li* | -lp | -pspath | -filepath | -filep* | -fullname | -destination | -des* | \
        -name | -n | -na | -nam | -newname | -ne* | -command | -com* | \
        -value | -va* | -encoding | -en* | -itemtype | -it* | -type | -ty* | -inputobject | -inp* | -filter | -filt* | \
        -include | -inc* | -exclude | -exc* | -delimiter | -deli* | -credential | -cr* | -stream | -st* | -width | -wi* | \
        -erroraction | -ea | -warningaction | -wa | -outvariable | -ov | -errorvariable | -ev | -target | -ta*)
        if ((! attached)); then
          val="${a[i + 1]-}"
          i+=1
        fi
        case "$name" in
          -path | -pa | -pat | -literalpath | -li* | -lp | -pspath | -filepath | -filep* | -fullname) BCCW_PS_PATH+=("$val") ;;
          -destination | -des*) BCCW_PS_DEST="$val" ;;
          -name | -n | -na | -nam | -newname | -ne*) BCCW_PS_NAME="$val" ;;
          -command | -com*) BCCW_PS_CMD="$val" ;;
          -target | -ta* | -value | -va*) BCCW_PS_TARGET="$val" ;;
          -itemtype | -it* | -type | -ty*) BCCW_PS_TYPE="${val,,}" ;;
          *) ;;
        esac
        ;;
      -recurse | -r | -re | -rec*) BCCW_PS_REC=1 ;;
      *) ;;
    esac
  done
}

bccw::ps_copy() {
  local verb="$1" dest s base src
  shift
  bccw::ps_args "$@"
  local -a srcs=(${BCCW_PS_PATH[@]+"${BCCW_PS_PATH[@]}"})
  local -a pos=(${BCCW_PS_POS[@]+"${BCCW_PS_POS[@]}"})
  dest="$BCCW_PS_DEST"
  if [[ "$verb" == rename ]]; then
    ((${#srcs[@]})) || { ((${#pos[@]})) && srcs=("${pos[0]}") && pos=("${pos[@]:1}"); }
    ((${#srcs[@]})) || return 0
    src="${srcs[0]}"
    bccw::check_target "$src" r
    base="${BCCW_PS_NAME:-${pos[0]-}}"
    [[ -n "$base" ]] || return 0
    src="${src//\\//}"
    [[ "$src" == */* ]] && base="${src%/*}/$base"
    bccw::check_target "$base" w
    return 0
  fi
  if [[ -z "$dest" ]]; then
    if ((${#srcs[@]})); then
      dest="${pos[0]-}"
    elif ((${#pos[@]} >= 2)); then
      dest="${pos[1]}"
      srcs=("${pos[0]}")
    fi
  elif ((${#srcs[@]} == 0 && ${#pos[@]})); then
    srcs=("${pos[0]}")
  fi
  [[ "$verb" == move ]] && for s in ${srcs[@]+"${srcs[@]}"}; do bccw::check_target "$s" r; done
  [[ -n "$dest" ]] || return 0
  bccw::check_target "$dest" w
  for s in ${srcs[@]+"${srcs[@]}"}; do
    base="${s//\\//}"
    base="${base%/}"
    base="${base##*/}"
    if [[ "$base" == . || "$base" == *'*'* ]]; then
      [[ "$verb" == move || $BCCW_PS_REC == 1 ]] && bccw::check_target "$dest" r
    elif [[ "$verb" == move || $BCCW_PS_REC == 1 ]]; then
      bccw::check_target "${dest%/}/$base" r
    else
      bccw::check_target "${dest%/}/$base" w
    fi
  done
}

bccw::ps_statement() {
  [[ -z "$BCCW_HIT" ]] || return 0
  local -a raw=() t=()
  local -i i
  local v p
  bccw::ps_tokens_to raw "$1"
  for ((i = 0; i < ${#raw[@]}; i++)); do
    if [[ "${raw[i]}" == $'\x01>' ]]; then
      p="${raw[i + 1]-}"
      [[ -n "$p" && "$p" != '&'* ]] && bccw::check_target "$p" w
      i+=1
      continue
    fi
    t+=("${raw[i]}")
  done
  ((${#t[@]})) || return 0
  if ((${#t[@]} >= 3)) && [[ "${t[1]}" == = && "${t[0]}" =~ ^\$\{?([A-Za-z_][A-Za-z0-9_:]*)\}?$ ]]; then
    BCCW_VARS[${BASH_REMATCH[1],,}]="${t[*]:2}"
    return 0
  fi
  [[ "${t[0]}" == '.' ]] && t=("${t[@]:1}")
  ((${#t[@]})) || return 0
  v="${t[0]//\\//}"
  v="${v##*/}"
  v="${v,,}"
  v="${v%.exe}"
  local -a rest=("${t[@]:1}")
  case "$v" in
    set-content | sc | add-content | ac | clear-content | clc | out-file | tee-object | tee | export-csv | epcsv | export-clixml)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      if ((${#BCCW_PS_PATH[@]})); then
        for p in "${BCCW_PS_PATH[@]}"; do bccw::check_target "$p" w; done
      elif ((${#BCCW_PS_POS[@]})); then
        bccw::check_target "${BCCW_PS_POS[0]}" w
      fi
      ;;
    new-item | ni | mkdir | md)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      p="${BCCW_PS_PATH[0]-${BCCW_PS_POS[0]-}}"
      if [[ -n "$BCCW_PS_NAME" ]]; then
        bccw::check_target "${p:-.}/$BCCW_PS_NAME" w
      elif [[ -n "$p" ]]; then
        bccw::check_target "$p" w
      fi
      if [[ "$BCCW_PS_TYPE" == sym* || "$BCCW_PS_TYPE" == hard* || "$BCCW_PS_TYPE" == junc* ]] && [[ -n "$BCCW_PS_TARGET" ]]; then
        bccw::check_target "$BCCW_PS_TARGET" r
      fi
      ;;
    remove-item | ri | rm | del | erase | rd | rmdir)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      for p in ${BCCW_PS_PATH[@]+"${BCCW_PS_PATH[@]}"} ${BCCW_PS_POS[@]+"${BCCW_PS_POS[@]}"}; do
        bccw::check_target "$p" r
      done
      ;;
    copy-item | copy | cpi | cp) bccw::ps_copy copy ${rest[@]+"${rest[@]}"} ;;
    move-item | move | mi | mv) bccw::ps_copy move ${rest[@]+"${rest[@]}"} ;;
    rename-item | rni | ren) bccw::ps_copy rename ${rest[@]+"${rest[@]}"} ;;
    set-location | sl | cd | chdir)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      bccw::cd "${BCCW_PS_PATH[0]-${BCCW_PS_POS[0]-}}"
      ;;
    push-location | pushd)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      bccw::pushd "${BCCW_PS_PATH[0]-${BCCW_PS_POS[0]-}}"
      ;;
    pop-location | popd) bccw::popd ;;
    invoke-expression | iex)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      BCCW_PQ+=("${BCCW_PS_CMD:-${BCCW_PS_POS[*]-}}")
      ;;
    *)
      if [[ "${1,,}" == *']::'* || "${1,,}" == *new-object* ]]; then
        bccw::textcheck "$1" && bccw::hit "a .NET file call"
      else
        bccw::check_words "${t[@]}"
      fi
      ;;
  esac
  return 0
}

bccw::ps_run() {
  local -a st=()
  local s
  bccw::ps_split_to st "${1//$'\r'/}"
  for s in ${st[@]+"${st[@]}"}; do
    [[ -n "${s//[[:space:]]/}" ]] || continue
    bccw::ps_statement "$s"
  done
}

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
