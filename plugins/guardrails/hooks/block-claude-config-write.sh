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

case "${BCCW_COMMAND,,}${BCCW_CWD_RAW,,}" in
  *claude* | *agent-hooks* | *'$'* | *'"'* | *"'"* | *\\* | *'`'* | *'{'* | *'*'* | *'?'*) ;;
  *) exit 0 ;;
esac

BCCW_RE_W='(\.claude|claude_config_dir)[^[:space:]/]*/+(settings(\.local)?\.json|hooks(/|$)|plugins/+cache(/|$)|plugins/+data/(.*/)?hooks(/|$))|agent-hooks'
BCCW_RE_R='(\.claude|claude_config_dir)[^[:space:]/]*(/+plugins(/+(cache|data))?)?/*$|(^|/)\.config/*$'
BCCW_HIT=""
BCCW_SEG_HEREDOC=0
declare -A BCCW_VARS=()
BCCW_BQ=()
BCCW_PQ=()

bccw::hit() { [[ -n "$BCCW_HIT" ]] || BCCW_HIT="$1"; }

bccw::is_abs() { [[ "$1" == /* || "$1" =~ ^[a-zA-Z]:/ ]]; }

bccw::norm_to() {
  local __nm_p="${2//\\//}" __nm_seg __nm_out="" __nm_drive=""
  local -a __nm_parts=() __nm_keep=()
  __nm_p="${__nm_p,,}"
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32) [[ "$__nm_p" =~ ^/([a-z])(/.*)?$ ]] && __nm_p="${BASH_REMATCH[1]}:${BASH_REMATCH[2]:-/}" ;;
    *) ;;
  esac
  if [[ "$__nm_p" =~ ^([a-z]:)(.*)$ ]]; then
    __nm_drive="${BASH_REMATCH[1]}"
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

BCCW_HOME_RAW="${HOME:-${USERPROFILE:-}}"
BCCW_HOME_RAW="${BCCW_HOME_RAW//\\//}"
BCCW_HOME=""
[[ -n "$BCCW_HOME_RAW" ]] && bccw::norm_to BCCW_HOME "$BCCW_HOME_RAW"
BCCW_FILES=()
BCCW_TREES=()
BCCW_DATA=()
for _bccw_u in "${CLAUDE_CONFIG_DIR:-}" "${BCCW_HOME_RAW:+$BCCW_HOME_RAW/.claude}"; do
  [[ -n "$_bccw_u" ]] || continue
  bccw::norm_to _bccw_u "$_bccw_u"
  BCCW_FILES+=("$_bccw_u/settings.json" "$_bccw_u/settings.local.json")
  BCCW_TREES+=("$_bccw_u/hooks" "$_bccw_u/plugins/cache")
  BCCW_DATA+=("$_bccw_u/plugins/data")
done
for _bccw_u in "${XDG_CONFIG_HOME:-}" "${BCCW_HOME_RAW:+$BCCW_HOME_RAW/.config}"; do
  [[ -n "$_bccw_u" ]] || continue
  bccw::norm_to _bccw_u "$_bccw_u"
  BCCW_TREES+=("$_bccw_u/agent-hooks")
done
unset _bccw_u

BCCW_CUR=""
BCCW_CUR_RAW="${BCCW_CWD_RAW//\\//}"
bccw::is_abs "$BCCW_CUR_RAW" && bccw::norm_to BCCW_CUR "$BCCW_CUR_RAW"
BCCW_CWD0="$BCCW_CUR"

BCCW_ROOTS=()
BCCW_ROOTS_DONE=0
bccw::project_roots() {
  ((BCCW_ROOTS_DONE)) && return 0
  BCCW_ROOTS_DONE=1
  local r out top common
  if [[ -n "${CLAUDE_PROJECT_DIR:-}" ]]; then
    bccw::norm_to r "$CLAUDE_PROJECT_DIR"
    BCCW_ROOTS+=("$r")
  fi
  [[ -n "$BCCW_CWD0" ]] || return 0
  BCCW_ROOTS+=("$BCCW_CWD0")
  out=$(git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null -C "$BCCW_CWD_RAW" \
    rev-parse --path-format=absolute --show-toplevel --git-common-dir 2>/dev/null) || return 0
  top="${out%%$'\n'*}"
  common="${out#*$'\n'}"
  common="${common%%$'\n'*}"
  [[ "$common" == */.git ]] && top="${common%/.git}"
  bccw::norm_to r "$top"
  BCCW_ROOTS+=("$r")
}

bccw::under() { [[ "$1" == "$2" || "$1" == "$2"/* ]]; }

bccw::protected() {
  local p="$1" r
  for r in ${BCCW_FILES[@]+"${BCCW_FILES[@]}"}; do [[ "$p" == "$r" ]] && return 0; done
  for r in ${BCCW_TREES[@]+"${BCCW_TREES[@]}"}; do bccw::under "$p" "$r" && return 0; done
  for r in ${BCCW_DATA[@]+"${BCCW_DATA[@]}"}; do
    [[ "$p" == "$r"/* && "/${p#"$r"/}" =~ /hooks(/|$) ]] && return 0
  done
  if [[ "$p" == */.claude/settings.json || "$p" == */.claude/settings.local.json ]]; then
    r="${p%/.claude/*}"
    [[ -n "$BCCW_CUR" && "$r" == "$BCCW_CUR" ]] && return 0
    bccw::project_roots
    local q
    for q in ${BCCW_ROOTS[@]+"${BCCW_ROOTS[@]}"}; do [[ "$r" == "$q" ]] && return 0; done
  fi
  return 1
}

bccw::ancestor() {
  local p="$1" r
  [[ "$p" == / || "$p" =~ ^[a-z]:/?$ ]] && return 0
  for r in ${BCCW_FILES[@]+"${BCCW_FILES[@]}"} ${BCCW_TREES[@]+"${BCCW_TREES[@]}"} ${BCCW_DATA[@]+"${BCCW_DATA[@]}"}; do
    [[ "$r" == "$p"/* ]] && return 0
  done
  [[ -n "$BCCW_CUR" && "$BCCW_CUR/.claude" == "$p"/* ]] && return 0
  [[ -n "$BCCW_CUR" && "$BCCW_CUR/.claude" == "$p" ]] && return 0
  bccw::project_roots
  for r in ${BCCW_ROOTS[@]+"${BCCW_ROOTS[@]}"}; do
    [[ "$r/.claude" == "$p" || "$r/.claude" == "$p"/* ]] && return 0
  done
  return 1
}

bccw::lookup_to() {
  local __lk_v=""
  case "$2" in
    home | env:home | userprofile | env:userprofile) __lk_v="$BCCW_HOME_RAW" ;;
    claude_config_dir | env:claude_config_dir) __lk_v="${CLAUDE_CONFIG_DIR:-}" ;;
    xdg_config_home | env:xdg_config_home) __lk_v="${XDG_CONFIG_HOME:-}" ;;
    claude_project_dir | env:claude_project_dir) __lk_v="${CLAUDE_PROJECT_DIR:-}" ;;
    pwd | env:pwd) __lk_v="$BCCW_CUR" ;;
    *) [[ -n "${BCCW_VARS[$2]+x}" ]] && __lk_v="${BCCW_VARS[$2]}" ;;
  esac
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
  __sb_w="${__sb_w,,}"
  bccw::home_tilde_to __sb_w "$__sb_w"
  while [[ "$__sb_w" =~ \$(\{(env:)?([a-z_][a-z0-9_]*)\}|(env:)?([a-z_][a-z0-9_]*)) ]] && ((__sb_i++ < 16)); do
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
    __sb_v="${__sb_v,,}"
    bccw::home_tilde_to __sb_v "$__sb_v"
    __sb_w="${__sb_w/"$__sb_m"/"$__sb_v"}"
  done
  printf -v "$1" '%s' "$__sb_w"
  [[ "$__sb_w" != *['$`']* ]]
}

bccw::resolve_to() {
  local __rs_w
  if ! bccw::substitute_to __rs_w "$2"; then
    printf -v "$1" '%s' "$__rs_w"
    return 1
  fi
  if ! bccw::is_abs "$__rs_w"; then
    if [[ -z "$BCCW_CUR" ]]; then
      printf -v "$1" '%s' "${BCCW_CUR_RAW,,}/$__rs_w"
      return 1
    fi
    __rs_w="$BCCW_CUR/$__rs_w"
  fi
  bccw::norm_to "$1" "$__rs_w"
}

bccw::check_target() {
  [[ -z "$BCCW_HIT" ]] || return 0
  local p
  if bccw::resolve_to p "$1"; then
    if bccw::protected "$p"; then
      bccw::hit "$p"
    elif [[ "$2" == r ]] && bccw::ancestor "$p"; then
      bccw::hit "$p"
    fi
  elif [[ "$p" =~ $BCCW_RE_W ]] || [[ "$2" == r && "$p" =~ $BCCW_RE_R ]]; then
    bccw::hit "$p"
  fi
  return 0
}

bccw::textcheck() {
  local t r
  bccw::substitute_to t "$1"
  [[ "$t" =~ $BCCW_RE_W ]] && return 0
  for r in ${BCCW_FILES[@]+"${BCCW_FILES[@]}"} ${BCCW_TREES[@]+"${BCCW_TREES[@]}"}; do
    [[ "$t" == *"$r"* ]] && return 0
  done
  return 1
}

bccw::cd() {
  local p
  if [[ -z "${1-}" || "$1" == "~" ]]; then
    BCCW_CUR="$BCCW_HOME"
  elif [[ "$1" == - ]]; then
    BCCW_CUR=""
    BCCW_CUR_RAW="-"
  elif bccw::resolve_to p "$1"; then
    BCCW_CUR="$p"
  else
    BCCW_CUR=""
    BCCW_CUR_RAW="$p"
  fi
}

# Splits the operands of verb $1 (words $2..) into BCCW_OPS, with -t into BCCW_TDIR,
# a recursive flag into BCCW_REC, and an in-place flag into BCCW_INPLACE.
bccw::split_opts() {
  local verb="$1" valopts="" w c rest
  shift
  local -a a=("$@")
  local -i i n=$# end=0 k
  BCCW_OPS=()
  BCCW_TDIR=""
  BCCW_REC=0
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
  [[ "$verb" == rsync || "$verb" == mv ]] && rec=1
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
  if [[ "$verb" == mv ]]; then
    for s in ${srcs[@]+"${srcs[@]}"}; do bccw::check_target "$s" r; done
  fi
  bccw::check_target "$dest" w
  for s in ${srcs[@]+"${srcs[@]}"}; do
    base="${s//\\//}"
    base="${base%/}"
    base="${base##*/}"
    if [[ "$base" == . || "$base" == *'*'* || "$s" == */ ]]; then
      ((rec)) && bccw::check_target "$dest" r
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
  local w p
  local -a paths=() a=("$@") exec=()
  local -i i n=$# del=0
  for ((i = 0; i < n; i++)); do
    w="${a[i]}"
    [[ "$w" == -* || "$w" == '(' || "$w" == '!' ]] && break
    paths+=("$w")
  done
  for (( ; i < n; i++)); do
    case "${a[i]}" in
      -delete) del=1 ;;
      -exec | -execdir | -ok | -okdir)
        exec=()
        for ((i++; i < n; i++)); do
          [[ "${a[i]}" == ';' || "${a[i]}" == '+' ]] && break
          exec+=("${a[i]}")
        done
        for p in ${paths[@]+"${paths[@]}"}; do
          ((${#exec[@]})) && bccw::check_words "${exec[@]//\{\}/${p%/}/_}"
        done
        ;;
      *) ;;
    esac
  done
  if ((del)); then
    for p in ${paths[@]+"${paths[@]}"}; do bccw::check_target "$p" r; done
  fi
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
      -c | -co* | /c | /command)
        BCCW_PQ+=("${a[*]:i+1}")
        return 0
        ;;
      -e | -ec | -en* | /encodedcommand)
        bccw::hit "an encoded PowerShell command"
        return 0
        ;;
      -file | -f | -fi*) return 0 ;;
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
  BCCW_VARS[${BASH_REMATCH[1],,}]="${BASH_REMATCH[2]}"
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
      command | builtin | exec | nohup | time | stdbuf | chronic | unbuffer | caffeinate)
        for ((i++; i < n; i++)); do [[ "${w[i]}" == -* ]] || break; done
        ;;
      *) break ;;
    esac
  done
  ((i < n)) || return 0
  local -a rest=("${w[@]:i+1}")
  case "$v" in
    cd | pushd | chdir | set-location | sl | push-location)
      x=""
      for x in ${rest[@]+"${rest[@]}"}; do [[ "$x" == -[LPe] ]] || break; done
      [[ "$x" == -[LPe] ]] && x=""
      bccw::cd "$x"
      ;;
    popd | pop-location) BCCW_CUR="" ;;
    export | declare | typeset | local | readonly)
      for x in ${rest[@]+"${rest[@]}"}; do bccw::record_assign "$x"; done
      ;;
    cp | mv | install | ln | rsync | scp) bccw::copy "$v" ${rest[@]+"${rest[@]}"} ;;
    tee | truncate | sponge | chmod | chown | chgrp | touch | mkdir) bccw::each_op w "$v" ${rest[@]+"${rest[@]}"} ;;
    rm | rmdir | unlink | shred) bccw::each_op r "$v" ${rest[@]+"${rest[@]}"} ;;
    sed | gsed)
      bccw::split_opts "$v" ${rest[@]+"${rest[@]}"}
      ((BCCW_INPLACE)) && bccw::each_op w "$v" ${rest[@]+"${rest[@]}"}
      ;;
    dd)
      for x in ${rest[@]+"${rest[@]}"}; do [[ "$x" == of=* ]] && bccw::check_target "${x#of=}" w; done
      ;;
    curl | wget) bccw::downloader "$v" ${rest[@]+"${rest[@]}"} ;;
    tar | bsdtar)
      for ((i = 0; i < ${#rest[@]}; i++)); do
        case "${rest[i]}" in
          -C | --directory) bccw::check_target "${rest[i + 1]-}" r ;;
          --directory=*) bccw::check_target "${rest[i]#*=}" r ;;
          *) ;;
        esac
      done
      ;;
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
    bash | sh | zsh | dash | ksh | mksh) bccw::shell_c ${rest[@]+"${rest[@]}"} ;;
    eval) BCCW_BQ+=("${rest[*]}") ;;
    pwsh | powershell) bccw::pwsh_c ${rest[@]+"${rest[@]}"} ;;
    *) ;;
  esac
  case "$v" in
    python* | py | node | nodejs | deno | bun | ruby | perl | php | lua | awk | gawk | mawk | osascript | rscript)
      for x in ${rest[@]+"${rest[@]}"}; do bccw::textcheck "$x" && bccw::hit "$x"; done
      ((BCCW_SEG_HEREDOC)) && bccw::textcheck "$BCCW_COMMAND" && bccw::hit "an inline script"
      [[ "$v" == perl ]] && bccw::split_opts perl ${rest[@]+"${rest[@]}"} &&
        ((BCCW_INPLACE)) && bccw::each_op w perl ${rest[@]+"${rest[@]}"}
      ;;
    *) ;;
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
# (positionals), BCCW_PS_DEST, BCCW_PS_NAME and BCCW_PS_REC.
bccw::ps_args() {
  local w name val
  local -a a=("$@")
  local -i i n=$#
  BCCW_PS_PATH=()
  BCCW_PS_POS=()
  BCCW_PS_DEST=""
  BCCW_PS_NAME=""
  BCCW_PS_CMD=""
  BCCW_PS_REC=0
  for ((i = 0; i < n; i++)); do
    w="${a[i]}"
    if [[ ! "$w" =~ ^-[A-Za-z] ]]; then
      BCCW_PS_POS+=("$w")
      continue
    fi
    name="${w,,}"
    val=""
    local -i attached=0
    if [[ "$name" == *:* ]]; then
      val="${w#*:}"
      name="${name%%:*}"
      attached=1
    fi
    case "$name" in
      -path | -pa | -pat | -literalpath | -li* | -lp | -pspath | -filepath | -filep* | -fullname | -destination | -des* | \
        -name | -n | -na | -nam | -newname | -ne* | -command | -co* | \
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
          -command | -co*) BCCW_PS_CMD="$val" ;;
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
    set-location | sl | cd | chdir | push-location | pushd)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      bccw::cd "${BCCW_PS_PATH[0]-${BCCW_PS_POS[0]-}}"
      ;;
    pop-location | popd) BCCW_CUR="" ;;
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
  bccw::textcheck "$BCCW_COMMAND" && bccw::hit "a command too long to read"
elif [[ "$BCCW_TOOL" == PowerShell ]]; then
  bccw::ps_run "$BCCW_COMMAND"
else
  hook::bash_parse_segments "$BCCW_COMMAND" bccw::segment
fi

_bccw_rounds=0
while [[ -z "$BCCW_HIT" ]] && ((${#BCCW_BQ[@]} + ${#BCCW_PQ[@]})); do
  if ((++_bccw_rounds > 16)); then
    for _bccw_t in ${BCCW_BQ[@]+"${BCCW_BQ[@]}"} ${BCCW_PQ[@]+"${BCCW_PQ[@]}"}; do
      bccw::textcheck "$_bccw_t" && bccw::hit "a nested command"
    done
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
  hook::json_escape_to _bccw_esc "guardrails: this command writes a Claude Code settings file, a deployed hook, or the installed plugin cache, which run or configure code in every future session, so it was refused. Reading them with cat, jq or grep stays allowed. Do not retry it another way. If it is still needed, show the owner the file and the exact change so they can make it themselves."
  hook::emit_document '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"'"$_bccw_esc"'"}}'
fi
exit 0
