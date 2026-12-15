#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-no-verify PreToolUse open 0 2
# shellcheck source=hook-json.sh
source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-git.sh
source "$_HOOK_SELF/hook-git.sh" || exit 70
# shellcheck source=hook-shell-words.sh
source "$_HOOK_SELF/hook-shell-words.sh" || exit 70
# shellcheck source=hook-bash-parse.sh
source "$_HOOK_SELF/hook-bash-parse.sh" || exit 70
# shellcheck source=hook-stdin.sh
source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
source "$_HOOK_SELF/hook-output.sh" || exit 70
# shellcheck source=hook-telemetry.sh
source "$_HOOK_SELF/hook-telemetry.sh" || exit 70
# shellcheck source=hook-git-parse.sh
source "$_HOOK_SELF/hook-git-parse.sh" || exit 70

start=${EPOCHREALTIME:-}

hook::buffer_stdin_to INPUT || {
  rc=$?
  ((rc == 2)) && exit 2
  exit 0
}

hook::require_jq_blocking "guardrails-block-no-verify" "block_no_verify_enabled"

jq_rc=0
hook::jq_fields "$INPUT" '.tool_input.command' '.tool_name' || jq_rc=$?
guard::payload_verdict "$jq_rc" || exit $(($? == 3 ? 0 : 2))

COMMAND="${HOOK_JQ_FIELDS[0]}"
[[ -n "$COMMAND" ]] || exit 0
TOOL_NAME="${HOOK_JQ_FIELDS[1]:-Bash}"

MAX_COMMAND_LEN=16384

SUBJECT=""
hook::extract_bash_subject_to SUBJECT "$TOOL_NAME" "$COMMAND"

HM_ALT=""
IFS=',' read -ra _hm_list <<<"${CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_HOOK_MANAGER_PREFIXES:-lefthook,husky,pre_commit,simple_git_hooks}"
for _hm in "${_hm_list[@]}"; do
  _hm="${_hm//[^a-zA-Z0-9_]/}"
  _hm="${_hm,,}"
  [[ -n "$_hm" ]] && HM_ALT="${HM_ALT:+$HM_ALT|}$_hm"
done
[[ -n "$HM_ALT" ]] || HM_ALT="lefthook"

PS_HM_ENV_DISABLED=0

emit_tel() {
  [[ -n "$start" ]] || return 0
  hook::telemetry_enabled || return 0
  local data
  hook::json_str_object_to data tool "$TOOL_NAME" subject "$SUBJECT" form "$2"
  hook::emit_telemetry "block-no-verify" "PreToolUse" "$1" "$start" "$data" "${CLAUDE_PROJECT_DIR:-}"
}

block() {
  local form="$1"
  shift
  (($#)) && printf '%s\n' "$@" >&2
  emit_tel "blocked" "$form"
  exit 2
}

BYPASS_FIX="Fix what the hook reports instead."
HOOK_INSTALL_FIX="Install hooks with the repository's hook manager (lefthook install) or ask the user to."

# Subcommands that run no commit, merge or push hook and cannot be an alias (git ignores an
# alias that hides a command), so -c core.hooksPath=/dev/null on them only switches hooks off.
DEVNULL_OK_SUBS=" rev-parse check-ignore check-attr worktree checkout switch status show log diff ls-files ls-tree cat-file fetch clone for-each-ref merge-base rev-list show-ref describe grep blame config branch remote "
CD_PREFIX=""

# Keys that point git at hooks: core.hooksPath, the hook.<name>.* family
# (https://git-scm.com/docs/git-config#Documentation/git-config.txt-hookltfriendly-namegtcommand),
# the include keys that load another config file carrying either, and init.templateDir,
# whose hooks/ git copies into .git/hooks on init or clone.
hook_config_key() {
  local k="${1,,}"
  [[ "$k" == core.hookspath || "$k" == hook.* || "$k" == include.path || "$k" == init.templatedir ]] && return 0
  [[ "$k" == includeif.* && "$k" == *.path ]]
}

# Keys whose value git runs as a command (https://git-scm.com/docs/git-config): core.sshCommand,
# core.pager, core.editor, core.askPass, sequence.editor, diff.external, diff.<driver>.textconv
# and .command, merge.<driver>.driver, filter.<driver>.clean, .smudge and .process,
# credential.helper and credential.<url>.helper, gpg.program and gpg.<format>.program,
# pager.<cmd>, remote.<name>.uploadpack and .receivepack, uploadpack.packObjectsHook.
command_config_key() {
  case "$1" in
    core.sshcommand | core.pager | core.editor | core.askpass | sequence.editor | diff.external | \
      credential.helper | gpg.program | uploadpack.packobjectshook) return 0 ;;
    diff.*.textconv | diff.*.command | merge.*.driver | filter.*.clean | filter.*.smudge | \
      filter.*.process | credential.*.helper | gpg.*.program | pager.* | remote.*.uploadpack | \
      remote.*.receivepack) return 0 ;;
    *) return 1 ;;
  esac
}

# A key and value that make git run a command later. core.fsmonitor runs anything but a
# boolean; alias.<name> runs a value starting with !; protocol.ext.allow lets ext:: URLs run
# commands unless it is never. Other command keys pass only a value that runs nothing of the
# agent's choosing (empty, a boolean, : or cat). An unreadable value ($, `, or ? for one the
# environment supplies) counts as a command.
hook_config_pair() {
  local k="${1,,}" v="${2,,}"
  hook_config_key "$k" && return 0
  [[ "$v" == *[\$\`]* ]] && v="?"
  v="${v#"${v%%[![:space:]]*}"}"
  case "$k" in
    core.fsmonitor)
      case "$v" in
        true | false | yes | no | on | off | 1 | 0 | '') return 1 ;;
        *) return 0 ;;
      esac
      ;;
    alias.*) [[ "$v" == '!'* || "$v" == '?' ]] ;;
    protocol.ext.allow) [[ "$v" != never ]] ;;
    *)
      command_config_key "$k" || return 1
      case "$v" in
        '' | true | false | yes | no | on | off | 0 | : | cat) return 1 ;;
        *) return 0 ;;
      esac
      ;;
  esac
}

HOOK_KEYS_ERE='(core\.(hookspath|fsmonitor|sshcommand|pager|editor|askpass)|hook\.|include\.path|includeif\.|init\.templatedir|sequence\.editor|diff\.|merge\.[^=]*\.driver|filter\.|credential\.[^=]*helper|gpg\.|pager\.|alias\.[^=]*=[[:space:]]*!|remote\.[^=]*\.(uploadpack|receivepack)|uploadpack\.packobjectshook|protocol\.ext\.allow)'
CONFIG_SECTIONS_ERE='^(core|hook|include|init|sequence|diff|merge|filter|credential|gpg|pager|alias|remote|uploadpack|protocol)(\.|$)'
# Text naming a hooks directory or git config file, for commands whose writes this hook cannot
# follow (interpreters, xargs, find -exec).
GIT_PATH_ERE='\.git[\\/]+(hooks|config)|\.gitconfig|\.config[\\/]+git[\\/]+config|\.githooks|\.husky|git-common-dir|git-path[[:space:]]+(hooks|config)'
HOME_REPOINT=0
SAW_GIT=0
REPO_HOOKS_DIR=""
REPO_HOOKS_READ=0

config_override_check() {
  local i cv key val kind sub="${HOOK_GITINV_SUB,,}" k
  local -a vals=(${HOOK_GITINV_CONFIG_VALUES[@]+"${HOOK_GITINV_CONFIG_VALUES[@]}"})
  local -a kinds=(${HOOK_GITINV_CONFIG_KINDS[@]+"${HOOK_GITINV_CONFIG_KINDS[@]}"})
  for ((k = HOOK_GITINV_GI + 1; k < HOOK_GITINV_SUB_IDX; k++)); do
    [[ "${HOOK_GITINV_WORDS[k]}" == -c?* ]] || continue
    vals+=("${HOOK_GITINV_WORDS[k]#-c}")
    kinds+=(attached)
  done
  # git clone -c/--config writes the key into the new clone's config.
  if [[ "$sub" == clone ]]; then
    for ((k = HOOK_GITINV_SUB_IDX + 1; k < ${#HOOK_GITINV_WORDS[@]}; k++)); do
      case "${HOOK_GITINV_WORDS[k]}" in
        -c | --config) vals+=("${HOOK_GITINV_WORDS[k + 1]-}") ;;
        --config=*) vals+=("${HOOK_GITINV_WORDS[k]#--config=}") ;;
        -c?*) vals+=("${HOOK_GITINV_WORDS[k]#-c}") ;;
        *) continue ;;
      esac
      kinds+=(clone)
    done
  fi
  for i in "${!vals[@]}"; do
    cv="${vals[i]}"
    key="${cv%%=*}"
    [[ "$key" == *[\$\`]* ]] && block "hook-config" \
      "BLOCKED: -c $key on git $HOOK_GITINV_SUB names its key through an expansion this hook cannot read, so it may set a hook key. Spell the key out. $HOOK_INSTALL_FIX"
    val=""
    [[ "$cv" == *=* ]] && val="${cv#*=}"
    [[ "${kinds[i]:-inline}" == env ]] && val="?"
    hook_config_pair "$key" "$val" || continue
    kind="${kinds[i]:-inline}"
    if [[ "${key,,}" == core.hookspath ]]; then
      [[ ("$sub" == commit || "$sub" == push) && "$kind" != attached ]] && continue
      [[ "$kind" == inline && "$val" == /dev/null && "$DEVNULL_OK_SUBS" == *" $sub "* ]] && continue
      block "hooksPath" \
        "BLOCKED: a core.hooksPath override on git $HOOK_GITINV_SUB runs the hooks in another directory or skips the verification hooks. Only -c core.hooksPath=/dev/null on a read or checkout subcommand (rev-parse, worktree, checkout, status, ...) is allowed. $BYPASS_FIX"
    fi
    block "hook-config" \
      "BLOCKED: -c $key on git $HOOK_GITINV_SUB defines, enables or loads a git hook or a command git runs, with no permission check. $HOOK_INSTALL_FIX"
  done
  case "$sub" in
    init | clone)
      for ((k = HOOK_GITINV_SUB_IDX + 1; k < ${#HOOK_GITINV_WORDS[@]}; k++)); do
        [[ "${HOOK_GITINV_WORDS[k]}" == --template || "${HOOK_GITINV_WORDS[k]}" == --template=* ]] &&
          block "hook-config" \
            "BLOCKED: git $sub --template copies that directory's hooks/ into .git/hooks, where git runs them with no permission check. $HOOK_INSTALL_FIX"
      done
      ;;
    *) ;;
  esac
  return 0
}

env_assign_check() {
  local name="${1%%=*}" val="${1#*=}" lc uname
  lc="${val,,}"
  uname="${name^^}"
  case "$uname" in
    GIT_CONFIG_KEY_[0-9]*)
      [[ "$val" == *[\$\`]* ]] || hook_config_pair "$val" "?" || return 0
      ;;
    GIT_CONFIG_PARAMETERS)
      [[ "$lc" =~ (^|[\'\"[:space:]])${HOOK_KEYS_ERE} ]] || return 0
      ;;
    GIT_CONFIG_GLOBAL | GIT_CONFIG_SYSTEM)
      [[ "$val" == /dev/null || "$val" == "\${$uname:-/dev/null}" || "$val" == "\${$uname-/dev/null}" ]] && return 0
      ;;
    GIT_TEMPLATE_DIR) ;;
    HOME | XDG_CONFIG_HOME)
      HOME_REPOINT=1
      return 0
      ;;
    *) return 0 ;;
  esac
  block "config-env" \
    "BLOCKED: $name=$val hands git a hook key or another config file through the environment, so git runs hooks this hook never saw. $HOOK_INSTALL_FIX"
}

env_config_check() {
  local -a w=("$@")
  local i=0 n=$#
  while ((i < n)) && [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do
    env_assign_check "${w[i]}"
    ((i++))
  done
  ((i < n)) || return 0
  case "${w[i]##*/}" in
    export | declare | typeset | readonly | local | env | sudo)
      for ((i++; i < n; i++)); do
        [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] && env_assign_check "${w[i]}"
      done
      ;;
    *) ;;
  esac
  return 0
}

# Sets the named variable to hooks, config or empty for a path the shell writes.
path_normalize_to() {
  local -n _pn="$1"
  local s="${2#/}/" part
  local -a out=()
  while [[ -n "$s" ]]; do
    part="${s%%/*}"
    s="${s#*/}"
    case "$part" in
      '' | .) ;;
      ..) ((${#out[@]})) && unset 'out[-1]' ;;
      *) out+=("$part") ;;
    esac
  done
  local IFS=/
  _pn="/${out[*]}"
}

# The core.hooksPath the repository around the working directory sets in its own config, read
# with builtins once per call (no git process), as an absolute path in REPO_HOOKS_DIR.
repo_hooks_dir_read() {
  ((REPO_HOOKS_READ)) && return 0
  REPO_HOOKS_READ=1
  local d="$PWD" top="" gd="" common line sect="" key val
  while [[ -n "$d" ]]; do
    if [[ -d "$d/.git" ]]; then
      top="$d" gd="$d/.git"
      break
    elif [[ -f "$d/.git" ]]; then
      top="$d"
      read -r line <"$d/.git" || [[ -n "$line" ]] || return 0
      gd="${line#gitdir: }"
      [[ "$gd" == /* ]] || gd="$d/$gd"
      break
    fi
    [[ "$d" == / ]] && return 0
    d="${d%/*}"
    [[ -n "$d" ]] || d=/
  done
  [[ -n "$gd" ]] || return 0
  common="$gd"
  if [[ -f "$gd/commondir" ]]; then
    read -r line <"$gd/commondir" || [[ -n "$line" ]] || return 0
    [[ "$line" == /* ]] && common="$line" || common="$gd/$line"
  fi
  [[ -f "$common/config" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line#"${line%%[![:space:]]*}"}"
    case "$line" in
      '['*)
        sect="${line,,}"
        sect="${sect#[}"
        sect="${sect%%]*}"
        sect="${sect//[[:space:]]/}"
        ;;
      *=*)
        [[ "$sect" == core ]] || continue
        key="${line%%=*}"
        key="${key//[[:space:]]/}"
        [[ "${key,,}" == hookspath ]] || continue
        val="${line#*=}"
        val="${val#"${val%%[![:space:]]*}"}"
        val="${val%"${val##*[![:space:]]}"}"
        val="${val#\"}"
        val="${val%\"}"
        ;;
      *) ;;
    esac
  done <"$common/config"
  [[ -n "${val:-}" && "$val" != /dev/null ]] || return 0
  [[ "$val" == \~/* ]] && val="$HOME/${val#\~/}"
  [[ "$val" == /* ]] || val="$top/$val"
  path_normalize_to REPO_HOOKS_DIR "$val"
  return 0
}

path_kind_to() {
  local -n _pk="$1"
  local p="${2//\\//}" lc gd dyn=0
  _pk=""
  [[ -n "$p" ]] || return 0
  lc="${p,,}"
  # bash expands a glob or brace the parser keeps as text, so one near git or hook fails closed.
  if [[ "$lc" == *[\*\?\[\{]* && "$lc" =~ (git|hook) ]]; then
    _pk=glob
    return 0
  fi
  [[ "$p" == \~ ]] && p="$HOME"
  [[ "$p" == \~/* ]] && p="$HOME/${p#\~/}"
  [[ "$p" != /* && "$p" != [\$\`]* && -n "$CD_PREFIX" ]] && p="$CD_PREFIX/${p#./}"
  while [[ "$p" == *//* ]]; do p="${p//\/\//\/}"; done
  while [[ "$p" == ?*/ ]]; do p="${p%/}"; done
  lc="${p,,}"
  [[ "$lc" == *'$'* || "$lc" == *'`'* ]] && dyn=1
  ((dyn)) || [[ "$p" != /* || "$p" != */.* ]] || path_normalize_to p "$p"
  lc="${p,,}"
  if [[ "$lc" =~ (^|/)\.git/hooks(/|$) || "$lc" =~ (^|/)\.(githooks|husky)(/|$) ]]; then
    _pk=hooks
  elif [[ "$lc" =~ (^|/)\.git/(worktrees/[^/]+/)?config(\.worktree)?$ || "$lc" =~ (^|/)\.?gitconfig$ ||
    "$lc" =~ (^|/)\.config/git/config$ ]]; then
    _pk=config
  elif ((dyn)); then
    # A variable directly naming the parent of hooks/ or config may be a git directory.
    if [[ "$lc" =~ git-path[[:space:]]+hooks || "$lc" =~ (^|/)[^/]*[\$\`][^/]*/hooks(/[^/]+)?$ ]] ||
      [[ "$lc" =~ (git-(common-)?dir|git_(common_)?dir) && "$lc" =~ /hooks(/|$) ]]; then
      _pk=hooks
    elif [[ "$lc" =~ git-path[[:space:]]+config || "$lc" =~ xdg_config_home\}?/git/config$ ||
      "$lc" =~ (^|/)[^/]*[\$\`][^/]*/config(\.worktree)?$ ]] ||
      [[ "$lc" =~ (git-(common-)?dir|git_(common_)?dir) && "$lc" =~ /config(\.worktree)?$ ]]; then
      _pk=config
    fi
  elif repo_hooks_dir_read && [[ -n "$REPO_HOOKS_DIR" && ("$p" == "$REPO_HOOKS_DIR" || "$p" == "$REPO_HOOKS_DIR"/*) ]]; then
    _pk=hooks
  elif [[ "$p" =~ ^(.*/)?hooks(/[^/]+)?$ ]]; then
    gd="${BASH_REMATCH[1]:-./}"
    [[ -f "${gd}HEAD" && -d "${gd}objects" ]] && _pk=hooks
  elif [[ "$p" =~ ^(.*/)?config(\.worktree)?$ ]]; then
    gd="${BASH_REMATCH[1]:-./}"
    [[ -f "${gd}HEAD" && -d "${gd}objects" ]] && _pk=config
  fi
  return 0
}

# A cd or pushd moves where later relative targets resolve; with no operand it goes home.
cd_track() {
  local p="${1//\\//}"
  [[ "$p" == \~ ]] && p="$HOME"
  [[ "$p" == \~/* ]] && p="$HOME/${p#\~/}"
  [[ "$p" != /* && "$p" != [\$\`]* && -n "$CD_PREFIX" ]] && p="$CD_PREFIX/${p#./}"
  CD_PREFIX="$p"
}

write_target() {
  local kind
  path_kind_to kind "$1"
  case "$kind" in
    hooks)
      block "hooks-dir-write" \
        "BLOCKED: this command writes into a git hooks directory ($1). Git runs what lands there on a later commit, merge or checkout, with no permission check. $HOOK_INSTALL_FIX"
      ;;
    config)
      block "git-config-write" \
        "BLOCKED: this command writes a git config file ($1) from the shell, which can set core.hooksPath, hook.<name>.command or another command key unseen. Use git config, which this hook checks, or ask the user."
      ;;
    glob)
      block "hooks-dir-write" \
        "BLOCKED: this command writes to a glob or brace pattern ($1) that may expand into a git hooks directory or config file. Spell the path out."
      ;;
    *) ;;
  esac
}

# An interpreter, xargs or find -exec writes where this hook cannot follow, so it fails closed
# when the command's text names a hooks directory or git config file anywhere, here-docs included.
opaque_writer_check() {
  local cmd="$1" a lc
  shift
  case "$cmd" in
    python* | node | nodejs | deno | bun | ruby | perl | awk | gawk | mawk | nawk | php | pwsh | powershell | xargs) ;;
    find)
      for a; do
        case "$a" in
          -exec | -execdir | -ok | -okdir) break ;;
          *) ;;
        esac
      done
      [[ "${a:-}" == -exec* || "${a:-}" == -ok* ]] || return 0
      ;;
    *) return 0 ;;
  esac
  lc="${COMMAND,,}"
  [[ "$lc" =~ $GIT_PATH_ERE ]] ||
    [[ "$lc" =~ (^|[^[:alnum:]_])\.git([^[:alnum:]_]|$) && "$lc" == *hooks* ]] ||
    { repo_hooks_dir_read && [[ -n "$REPO_HOOKS_DIR" && "$lc" == *"${REPO_HOOKS_DIR##*/}"* ]]; } ||
    return 0
  block "hooks-dir-write" \
    "BLOCKED: $cmd runs code this hook cannot follow, in a command that names a git hooks directory or config file. Write hooks with the repository's hook manager (lefthook install) and config with git config, or ask the user."
}

# A directory receiving files: itself, and the hooks/ and config it may hold or a source names.
write_dir_target() {
  local d="$1" s
  shift
  write_target "$d"
  write_target "$d/hooks/x"
  write_target "$d/config"
  for s; do
    s="${s%/}"
    write_target "$d/${s##*/}"
  done
}

file_write_check() {
  local -a w=("$@") ops=() args=()
  local i n=$# cmd a tdir="" inplace=0 kind
  for i in "${!HOOK_SEG_REDIR_OP[@]}"; do
    case "${HOOK_SEG_REDIR_OP[i]}" in
      '>' | '>>' | '>|' | '<>') write_target "${HOOK_SEG_REDIR_TARGET[i]}" ;;
      '>&') [[ "${HOOK_SEG_REDIR_TARGET[i]}" =~ ^([0-9]+|-)$ ]] || write_target "${HOOK_SEG_REDIR_TARGET[i]}" ;;
      *) ;;
    esac
  done
  i=0
  while ((i < n)); do
    if [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
      ((i++))
      continue
    fi
    case "${w[i]##*/}" in
      sudo | doas | env | command | nice | nohup | exec | builtin | time | stdbuf | ionice | timeout)
        a="${w[i]##*/}"
        ((i++))
        while ((i < n)) && [[ "${w[i]}" == -* ]]; do
          case "${w[i]}" in
            -u | -g | -C | -D | -h | -p | -r | -t | -T | -U | -n | -s | -k) ((i += 2)) ;;
            *) ((i++)) ;;
          esac
        done
        [[ "$a" == timeout ]] && ((i++))
        ;;
      *) break ;;
    esac
  done
  ((i < n)) || return 0
  cmd="${w[i]##*/}"
  cmd="${cmd,,}"
  cmd="${cmd%.exe}"
  args=("${w[@]:i+1}")
  opaque_writer_check "$cmd" ${args[@]+"${args[@]}"}
  case "$cmd" in
    cd | pushd)
      kind=""
      for a in ${args[@]+"${args[@]}"}; do
        [[ "$a" == -* ]] && continue
        kind=dir
        cd_track "$a"
        break
      done
      [[ -n "$kind" ]] || cd_track "$HOME"
      ;;
    tee | chmod)
      for a in ${args[@]+"${args[@]}"}; do
        [[ "$a" == -* && "$cmd" == tee ]] && continue
        write_target "$a"
      done
      ;;
    cp | mv | install | ln | rsync)
      for ((i = 0; i < ${#args[@]}; i++)); do
        a="${args[i]}"
        case "$a" in
          -t | --target-directory) tdir="${args[i + 1]-}" && ((i++)) ;;
          --target-directory=*) tdir="${a#*=}" ;;
          -t?*) tdir="${a#-t}" ;;
          -*) ;;
          *) ops+=("$a") ;;
        esac
      done
      # A link to a hooks directory or config file is an alias later writes go through.
      if [[ "$cmd" == ln ]]; then
        for a in ${ops[@]+"${ops[@]}"}; do write_target "$a"; done
        ((${#ops[@]} == 1)) && write_target "./${ops[0]##*/}"
      fi
      if [[ -n "$tdir" ]]; then
        write_dir_target "$tdir" ${ops[@]+"${ops[@]}"}
      elif ((${#ops[@]} > 1)); then
        # Options can follow the operands (install SRC DEST -m 755), so every operand after
        # the first may be the destination; the first is only ever a source.
        for a in "${ops[@]:1}"; do write_dir_target "$a" "${ops[0]}"; done
      fi
      ;;
    tar | unzip | bsdtar)
      for ((i = 0; i < ${#args[@]}; i++)); do
        a="${args[i]}"
        case "$a" in
          -C | --directory) write_dir_target "${args[i + 1]-}" ;;
          -d) [[ "$cmd" == unzip ]] && write_dir_target "${args[i + 1]-}" ;;
          --directory=*) write_dir_target "${a#*=}" ;;
          *) ;;
        esac
      done
      ;;
    dd)
      for a in ${args[@]+"${args[@]}"}; do
        [[ "$a" == of=* ]] && write_target "${a#of=}"
      done
      ;;
    sed | perl | ruby)
      for a in ${args[@]+"${args[@]}"}; do
        [[ "$a" =~ ^-[A-Za-z]*i || "$a" == --in-place* ]] && inplace=1
      done
      ((inplace)) || return 0
      for a in ${args[@]+"${args[@]}"}; do
        [[ "$a" == -* ]] || write_target "$a"
      done
      ;;
    curl | wget)
      # curl: -o/--output file, --output-dir dir, -O names the file after the URL.
      # wget: -O/--output-document file, -P/--directory-prefix dir, saves to the cwd by default.
      local of=o olong=--output df="" dlong=--output-dir remote=0
      [[ "$cmd" == wget ]] && of=O olong=--output-document df=P dlong=--directory-prefix remote=1
      for ((i = 0; i < ${#args[@]}; i++)); do
        a="${args[i]}"
        if [[ "$a" == "$olong" || "$a" == "$dlong" || "$a" =~ ^-[A-Za-z]*[$of$df]$ ]]; then
          write_target "${args[i + 1]-}"
          ((i++))
        elif [[ "$a" == "$olong="* || "$a" == "$dlong="* ]]; then
          write_target "${a#*=}"
        elif [[ "$a" == -["$of$df"]?* ]]; then
          write_target "${a:2}"
        elif [[ "$cmd" == curl && ("$a" == --remote-name* || "$a" =~ ^-[A-Za-z]*O[A-Za-z]*$) ]]; then
          remote=1
        fi
      done
      ((remote)) && write_target "./downloaded-file"
      ;;
    *) ;;
  esac
  return 0
}

CD_PREFIX="$PWD"

ALIAS_NAMES=()
ALIAS_VALUES=()
ALIAS_DEPTH=0

alias_record() {
  local key
  local -a pos=()
  while (($# > 0)); do
    case "$1" in
      --get | --get-all | --get-regexp | --get-urlmatch | --get-color | --get-colorbool | \
        --unset | --unset-all | --remove-section | --rename-section | -l | --list | -e | --edit) return 0 ;;
      -f | --file | --blob | -t | --type | --default | --comment) shift ;;
      -*) ;;
      *) pos+=("$1") ;;
    esac
    shift
  done
  case "${pos[0]:-}" in
    get | unset | list | edit | remove-section | rename-section) return 0 ;;
    set) pos=("${pos[@]:1}") ;;
    *) ;;
  esac
  ((${#pos[@]} >= 2)) || return 0
  key="${pos[0],,}"
  [[ "$key" == alias.?* ]] || return 0
  ALIAS_NAMES+=("${key#alias.}")
  ALIAS_VALUES+=("${pos[1]}")
}

config_edit_block() {
  block "git-config-write" \
    "BLOCKED: git config --edit lets its editor write any key, core.hooksPath and hook.<name>.command included, past this check. Set the key with git config <key> <value>, or ask the user."
}

hookspath_write_check() {
  local -a pos=()
  local scoped=0 rename=0 top f
  while (($# > 0)); do
    case "$1" in
      --get | --get-all | --get-regexp | --get-urlmatch | --unset | --unset-all | \
        --remove-section | -l | --list) return 0 ;;
      --rename-section) rename=1 ;;
      -e | --edit) config_edit_block ;;
      -f | --file | --blob)
        scoped=1
        shift
        ;;
      -t | --type | --default | --comment) shift ;;
      --local | --add | --replace-all | --fixed-value | --no-includes | --includes | --show-origin) ;;
      -*) scoped=1 ;;
      *) pos+=("$1") ;;
    esac
    shift
  done
  case "${pos[0]:-}" in
    get | unset | list | remove-section) return 0 ;;
    rename-section)
      rename=1
      pos=("${pos[@]:1}")
      ;;
    edit) config_edit_block ;;
    set) pos=("${pos[@]:1}") ;;
    *) ;;
  esac
  if ((rename)); then
    ((${#pos[@]})) || return 0
    # A section renamed into core, hook, include, includeIf or init carries its keys there.
    f="${pos[${#pos[@]} - 1]}"
    f="${f,,}"
    [[ "$f" =~ $CONFIG_SECTIONS_ERE || "$f" == includeif* || "$f" == *[\$\`]* ]] &&
      block "hook-config" \
        "BLOCKED: git config --rename-section into ${pos[${#pos[@]} - 1]} can turn keys written elsewhere into a hook key or a key whose value git runs as a command. $HOOK_INSTALL_FIX"
    return 0
  fi
  ((${#pos[@]} >= 2)) || return 0
  [[ "${pos[0]}" == *[\$\`]* ]] && block "hook-config" \
    "BLOCKED: git config ${pos[0]} names its key through an expansion this hook cannot read, so it may set a hook key. Spell the key out. $HOOK_INSTALL_FIX"
  if [[ "${pos[0],,}" != core.hookspath ]]; then
    hook_config_pair "${pos[0]}" "${pos[1]}" || return 0
    block "hook-config" \
      "BLOCKED: git config ${pos[0]} defines, enables or loads a git hook or a command git runs later (hook.<name>.*, include.path, init.templateDir, core.fsmonitor, an editor, pager, helper, driver or ! alias), with no permission check. Setting these keys is owner work. $HOOK_INSTALL_FIX"
  fi
  ((HOOK_GITINV_SUB_IDX == HOOK_GITINV_GI + 1)) || scoped=1
  if [[ "${pos[1]}" == .githooks ]] && ((scoped == 0)); then
    top="$(hook::git_untrusted rev-parse --show-toplevel 2>/dev/null)" || top=""
    if [[ -n "$top" && -d "$top/.githooks" && ! -L "$top/.githooks" ]]; then
      for f in "$top"/.githooks/{pre-commit,pre-push,commit-msg}; do
        [[ -f "$f" && ! -L "$f" ]] && grep -qs '^# checks-dispatcher v1$' "$f" && return 0
      done
    fi
  fi
  block "hooksPath-config" \
    "BLOCKED: git config core.hooksPath ${pos[1]} points every later commit and push at other hooks. Only .githooks, set at local scope while it holds the guardrails dispatcher, is allowed. $BYPASS_FIX"
}

alias_expand() {
  local name="${1,,}" idx=$2 i v
  local -a ALIAS_HEAD ALIAS_TAIL defs=()
  if [[ "$HOOK_GITINV_ALIAS_TERM" == "config-env" ]]; then
    guard::refuse_config_env_alias "$1"
    block "config-env-alias"
  fi
  [[ "$HOOK_GITINV_ALIAS_TERM" == "inline" ]] && defs=("${HOOK_GITINV_ALIAS_EXPS[@]}")
  shift 2
  ALIAS_HEAD=("${@:1:idx}")
  ALIAS_TAIL=("${@:idx+2}")
  ((ALIAS_DEPTH < 5)) || return 0
  for ((i = ${#ALIAS_NAMES[@]} - 1; i >= 0; i--)); do
    [[ "${ALIAS_NAMES[i]}" == "$name" ]] || continue
    defs+=("${ALIAS_VALUES[i]}")
    break
  done
  for v in ${defs[@]+"${defs[@]}"}; do
    ((ALIAS_DEPTH++))
    if [[ "$v" == '!'* ]]; then
      hook::bash_parse_segments "${v:1}" alias_recheck_shell
    else
      hook::bash_parse_segments "git $v" alias_recheck
    fi
    ((ALIAS_DEPTH--))
  done
}

# shellcheck disable=SC2329  # invoked indirectly as the hook::bash_parse_segments callback
alias_recheck() {
  check_segment "${ALIAS_HEAD[@]}" "${@:2}" ${ALIAS_TAIL[@]+"${ALIAS_TAIL[@]}"}
}

# shellcheck disable=SC2329  # invoked indirectly as the hook::bash_parse_segments callback
alias_recheck_shell() {
  check_segment "$@" ${ALIAS_TAIL[@]+"${ALIAS_TAIL[@]}"}
}

# shellcheck disable=SC1003  # '\' compares a literal backslash char, not a quote escape
# shellcheck disable=SC2329  # invoked indirectly as the hook::bash_parse_segments callback
check_segment() {
  local -a w=("$@")
  local nseg gi k x lc ch rest sub sub_idx cv

  if hook::shell_c_operand "$@"; then
    hook::bash_parse_segments "$HOOK_SHELL_C_OPERAND" check_segment
    return 0
  fi

  env_config_check "$@"
  file_write_check "$@"

  hook::git_invocation "${w[@]}" || (($? == 3)) || return 0
  SAW_GIT=1
  gi=$HOOK_GITINV_GI
  w=("${HOOK_GITINV_WORDS[@]}")
  nseg=${#w[@]}
  sub=$HOOK_GITINV_SUB
  sub_idx=$HOOK_GITINV_SUB_IDX
  config_override_check
  case "$sub" in
    commit | push) ;;
    config)
      hookspath_write_check "${w[@]:sub_idx+1}"
      alias_record "${w[@]:sub_idx+1}"
      return 0
      ;;
    *)
      alias_expand "$sub" "$sub_idx" "${w[@]}"
      return 0
      ;;
  esac

  for cv in ${HOOK_GITINV_CONFIG_VALUES[@]+"${HOOK_GITINV_CONFIG_VALUES[@]}"}; do
    lc="${cv,,}"
    [[ "$lc" == *core.hookspath=* ]] && block "hooksPath" \
      "BLOCKED: a core.hooksPath override disables every git hook. $BYPASS_FIX"
  done

  for ((k = 0; k < gi; k++)); do
    lc="${w[k],,}"
    [[ "$lc" =~ ^(${HM_ALT})[_a-z0-9]*=(0|false)$ ]] && block "hook-manager-env" \
      "BLOCKED: ${w[k]} disables the hook manager for this git $sub. $BYPASS_FIX"
  done

  ((PS_HM_ENV_DISABLED)) && block "hook-manager-env" \
    "BLOCKED: a hook-manager env var set to 0 or false (HUSKY, LEFTHOOK, ...) disables the hooks for this git $sub. $BYPASS_FIX"

  local nv_msg="BLOCKED: --no-verify / -n skips the hooks on this git $sub. $BYPASS_FIX"
  k=$((sub_idx + 1))
  while ((k < nseg)); do
    x="${w[k]}"
    case "$x" in
      -m | --message | -F | --file | -t | --template | -c | -C | --author | --date)
        ((k += 2))
        continue
        ;;
      --message=* | --file=* | --template=* | --author=* | --date=*)
        ((k++))
        continue
        ;;
      *) ;;
    esac
    [[ "$x" == "--no-verify" ]] && block "no-verify" "$nv_msg"
    if [[ "$sub" == "commit" && "$x" =~ ^-[A-Za-z]+$ ]]; then
      rest="${x#-}"
      for ((ch = 0; ch < ${#rest}; ch++)); do
        case "${rest:ch:1}" in
          n) block "no-verify" "$nv_msg" ;;
          m | F | c | C | t | u | S | G)
            if ((ch + 1 < ${#rest})); then
              ((k++))
            elif ((k + 1 < nseg)); then
              ((k += 2))
            else
              ((k++))
            fi
            continue 2
            ;;
          *) ;;
        esac
      done
    fi
    ((k++))
  done

  return 0
}

if ((${#COMMAND} > MAX_COMMAND_LEN)); then
  block "too-long" \
    "BLOCKED: command over $MAX_COMMAND_LEN chars is too long to check. Split it into shorter commands."
fi

sink_allowed() {
  local tok="$1" list=",${CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW:-},"
  case "$tok" in
    ps-unparsable-dynamic-invocation | ps-unparsable-launcher | \
      ps-unparsable-special-construct | ps-unparsable-herestring-unbalanced | \
      ps-unparsable-herestring-subexpr) ;;
    *) return 1 ;;
  esac
  [[ "$list" == *,"$tok",* ]]
}

ps_env_disables_hook_manager() {
  local lc="${1,,}" scan head tail q=$'[\'"]?'
  [[ "$lc" == *env:* ]] || return 1
  ps::blank_herestrings "$1"
  ps::blank_quoted_spans_to scan "$PS_BLANKED"
  scan="${scan,,}"
  head="\\\$(\\{env:|env:)(${HM_ALT})[_a-z0-9]*\\}?[[:space:]]*="
  tail="[[:space:]]*${q}(0|false)${q}([^[:alnum:]_]|\$)"
  [[ "$scan" =~ $head ]] && [[ "$lc" =~ ${head}${tail} ]] && return 0
  [[ "$scan" =~ (^|[^[:alnum:]_-])(set-item|si)[[:space:]] ]] && ps_set_item_disables "$lc"
}

# Splits PowerShell text into words, a quoted string kept whole, and statement separators.
ps_tokens() {
  local s="$1"
  PS_TOK=()
  while :; do
    s="${s#"${s%%[![:space:]]*}"}"
    [[ -n "$s" ]] || break
    if [[ "$s" =~ ^(\'[^\']*\'|\"[^\"]*\")(.*)$ ]] || [[ "$s" =~ ^([\;\|\{\}\(\)])(.*)$ ]] ||
      [[ "$s" =~ ^([^[:space:]\;\|\{\}\(\)]+)(.*)$ ]]; then
      PS_TOK+=("${BASH_REMATCH[1]}")
      s="${BASH_REMATCH[2]}"
    else
      break
    fi
  done
}

# File writes by PowerShell cmdlets and the > operator, judged like the Bash writers.
ps_write_check() {
  local text="${1//$'\r'/ }" t
  local -a st=()
  text="${text//$'\n'/ ; }"
  ps_tokens "$text"
  for t in ${PS_TOK[@]+"${PS_TOK[@]}"} ';'; do
    case "$t" in
      ';' | '|' | '{' | '}' | '(' | ')' | '&&' | '||')
        ((${#st[@]})) && ps_statement "${st[@]}"
        st=()
        ;;
      *) st+=("$t") ;;
    esac
  done
  return 0
}

ps_statement() {
  local -a a=("$@") pos=() paths=() names=() values=()
  local i t n cmd want="" dest="" p
  for ((i = 0; i < ${#a[@]}; i++)); do
    t="${a[i]}"
    if [[ "$t" =~ ^[0-9*]?\>\>?$ ]]; then
      p="${a[i + 1]-}"
      write_target "${p//[\'\"]/}"
    elif [[ "$t" =~ ^[0-9*]?\>\>?([^\&].*)$ ]]; then
      p="${BASH_REMATCH[1]}"
      write_target "${p//[\'\"]/}"
    fi
  done
  [[ "${a[0]}" == '&' || "${a[0]}" == '.' ]] && a=("${a[@]:1}")
  ((${#a[@]})) || return 0
  cmd="${a[0]//[\'\"]/}"
  cmd="${cmd##*[\\/]}"
  cmd="${cmd,,}"
  cmd="${cmd%.exe}"
  opaque_writer_check "$cmd"
  for ((i = 1; i < ${#a[@]}; i++)); do
    t="${a[i]//[\'\"]/}"
    [[ "$t" =~ ^[0-9*]?\>\>? ]] && {
      [[ "$t" =~ ^[0-9*]?\>\>?$ ]] && ((i++))
      continue
    }
    if [[ -n "$want" ]]; then
      case "$want" in
        path) paths+=("$t") ;;
        dest) dest="$t" ;;
        name) names+=("$t") ;;
        value) values+=("$t") ;;
        *) ;;
      esac
      want=""
    elif [[ "$t" =~ ^-([A-Za-z]+)(:(.*))?$ ]]; then
      n="${BASH_REMATCH[1],,}"
      case "$n" in
        pa* | li* | lp | ps* | fi | fil | filep*) want=path ;;
        des*) want=dest ;;
        na*) want=name ;;
        ta* | va*) want=value ;;
        en* | it* | ty* | del* | wi* | st* | filt* | inc* | exc* | cr*) want=skip ;;
        *) want="" ;;
      esac
      if [[ -n "$want" && -n "${BASH_REMATCH[2]}" ]]; then
        p="${BASH_REMATCH[3]}"
        case "$want" in
          path) paths+=("$p") ;;
          dest) dest="$p" ;;
          name) names+=("$p") ;;
          value) values+=("$p") ;;
          *) ;;
        esac
        want=""
      fi
    else
      pos+=("$t")
    fi
  done
  case "$cmd" in
    set-location | sl | cd | chdir | push-location | pushd)
      p="${paths[0]:-${pos[0]:-}}"
      [[ -n "$p" ]] && cd_track "$p"
      ;;
    set-content | sc | add-content | ac | out-file | tee-object | tee)
      for p in ${paths[@]+"${paths[@]}"} "${pos[0]:-}"; do write_target "$p"; done
      ;;
    new-item | ni | mkdir | md)
      for p in ${paths[@]+"${paths[@]}"} ${pos[@]+"${pos[@]}"} ${values[@]+"${values[@]}"}; do write_target "$p"; done
      for t in ${names[@]+"${names[@]}"}; do
        write_target "$t"
        for p in ${paths[@]+"${paths[@]}"}; do write_target "$p/$t"; done
      done
      ;;
    copy-item | copy | cp | cpi | move-item | move | mv | mi)
      p="${paths[0]:-${pos[0]:-}}"
      [[ -n "$dest" ]] || { ((${#paths[@]})) && dest="${pos[0]:-}" || dest="${pos[1]:-}"; }
      [[ -n "$dest" ]] && write_dir_target "$dest" ${p:+"$p"}
      ;;
    *) ;;
  esac
  return 0
}

ps_env_sets_hook_config() {
  local lc="${1,,}" scan head q=$'[\'"]?' sev
  [[ "$lc" == *git_config_* || "$lc" == *git_template_dir* || "$lc" == *env:*home* ]] || return 1
  ps::blank_herestrings "$1"
  ps::blank_quoted_spans_to scan "$PS_BLANKED"
  scan="${scan,,}"
  head='\$(\{env:|env:)(home|xdg_config_home)\}?[[:space:]]*='
  [[ "$scan" =~ $head && "$scan" =~ (^|[^[:alnum:]_.-])git(\.exe)?([[:space:]]|$) ]] && return 0
  head='\$(\{env:|env:)git_config_(key_[0-9]+|parameters)\}?[[:space:]]*='
  [[ "$scan" =~ $head && "$lc" =~ ${head}[^\;]*${HOOK_KEYS_ERE} ]] && return 0
  head='\$(\{env:|env:)git_template_dir\}?[[:space:]]*='
  [[ "$scan" =~ $head ]] && return 0
  head='\$(\{env:|env:)git_config_(global|system)\}?[[:space:]]*='
  if [[ "$scan" =~ $head && "$lc" =~ ${head}[[:space:]]*${q}([^\'\"\;[:space:]]*) ]]; then
    [[ "${BASH_REMATCH[3]}" != /dev/null ]] && return 0
  fi
  [[ "$scan" == *setenvironmentvariable* ]] || return 1
  sev=$'setenvironmentvariable\\([[:space:]]*[\'"]git_'
  [[ "$lc" =~ ${sev}config_(key_[0-9]+|parameters)[\'\"][[:space:]]*,[^\)]*${HOOK_KEYS_ERE} ]] && return 0
  [[ "$lc" =~ ${sev}(config_global|config_system|template_dir)[\'\"] ]]
}

ps_set_item_disables() {
  local rest="$1" tok name want path val
  local -a toks
  local re=$'(^|[^[:alnum:]_-])(set-item|si)[[:space:]]+([^;|&)}\r\n]*)'
  while [[ "$rest" =~ $re ]]; do
    read -ra toks <<<"${BASH_REMATCH[3]}"
    rest="${rest#*"${BASH_REMATCH[0]}"}"
    path="" val="" want=""
    for tok in ${toks[@]+"${toks[@]}"}; do
      tok="${tok//[\'\"]/}"
      if [[ -n "$want" ]]; then
        [[ "$want" == path ]] && path="$tok" || val="$tok"
        want=""
      elif [[ "$tok" =~ ^-([a-z]+)(:(.*))?$ ]]; then
        name="${BASH_REMATCH[1]}"
        want=""
        if [[ value == "$name"* ]]; then
          want=value
        elif [[ literalpath == "$name"* ]] || { [[ path == "$name"* ]] && ((${#name} > 1)); }; then
          want=path
        fi
        if [[ -n "$want" && -n "${BASH_REMATCH[2]}" ]]; then
          [[ "$want" == path ]] && path="${BASH_REMATCH[3]}" || val="${BASH_REMATCH[3]}"
          want=""
        fi
      elif [[ -z "$path" ]]; then
        path="$tok"
      else
        val="$tok"
      fi
    done
    [[ "$path" =~ ^env:[\\/]?(${HM_ALT})[_a-z0-9]*$ && "$val" =~ ^(0|false)$ ]] && return 0
  done
  return 1
}

if [[ "$TOOL_NAME" == "PowerShell" ]]; then
  # shellcheck source=guard-requires.sh
  declare -F guard::require_libs >/dev/null || source "$_HOOK_SELF/guard-requires.sh"
  guard::require_libs
  ps_env_disables_hook_manager "$COMMAND" && PS_HM_ENV_DISABLED=1
  ps_env_sets_hook_config "$COMMAND" && block "config-env" \
    "BLOCKED: this command hands git a hook key or another config file through GIT_CONFIG_* environment variables, or repoints HOME or XDG_CONFIG_HOME around git, so git runs hooks this hook never saw. $HOOK_INSTALL_FIX"
  ps_write_check "$COMMAND"
  ps::classify_git_command "$TOOL_NAME" "$COMMAND" "readonly-ok"
  _ps_rc=$?
  _ps_sink_attempts=0
  while ((_ps_rc == 2)); do
    if ((PS_REDUCTION_UNTRUSTED)); then
      PS_SINK_TRIGGER="${PS_REDUCTION_UNTRUSTED_REASON:-herestring-comment-char}"
      ps::print_unparsable_block_message "$COMMAND"
      emit_tel "blocked" "powershell-unparsable-${PS_SINK_TRIGGER}"
      exit 2
    fi
    if ((_ps_sink_attempts > 4)); then
      ps::print_sink_budget_message
      emit_tel "blocked" "powershell-unparsable-budget-exhausted"
      exit 2
    fi
    sink_allow="ps-unparsable-${PS_SINK_TRIGGER:-unknown}"
    if ! sink_allowed "$sink_allow"; then
      ps::print_unparsable_block_message "$COMMAND"
      emit_tel "blocked" "powershell-unparsable-${PS_SINK_TRIGGER:-unknown}"
      exit 2
    fi
    ps::blank_sink_opaque_regions "$COMMAND" "${PS_SINK_TRIGGER:-unknown}"
    COMMAND="$PS_SAFE_COMMAND"
    if [[ -z "${COMMAND//[[:space:]]/}" ]]; then
      emit_tel "ok" ""
      exit 0
    fi
    _ps_sink_attempts=$((_ps_sink_attempts + 1))
    ps::classify_git_command "$TOOL_NAME" "$COMMAND" "readonly-ok"
    _ps_rc=$?
  done
  case $_ps_rc in
    1) exit 0 ;;
    *) COMMAND="$PS_SAFE_COMMAND" ;;
  esac
fi

hook::bash_parse_segments "$COMMAND" check_segment

# HOME and XDG_CONFIG_HOME choose which global git config git reads, like GIT_CONFIG_GLOBAL.
((HOME_REPOINT && SAW_GIT)) && block "config-env" \
  "BLOCKED: this command repoints HOME or XDG_CONFIG_HOME and runs git, so git reads a global config this hook never saw. $HOOK_INSTALL_FIX"

emit_tel "ok" ""
exit 0
