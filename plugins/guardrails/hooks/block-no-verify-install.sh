# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: COMMAND, *_FIX, HOOK_GITINV_*, HOOK_SEG_REDIR_* and PS_BLANKED come from block-no-verify.sh and its libraries

[[ -n "${_BNV_INSTALL_LOADED:-}" ]] && return 0
_BNV_INSTALL_LOADED=1

# https://git-scm.com/docs/git-config#Documentation/git-config.txt-alias
SUBS_RUNNING_NO_COMMIT_OR_PUSH_HOOK=" rev-parse check-ignore check-attr worktree checkout switch status show log diff ls-files ls-tree cat-file fetch clone for-each-ref merge-base rev-list show-ref describe grep blame config branch remote "
CD_PREFIX="$PWD"
CD_UNKNOWN=$'\x01unknown'
REPO_HOOKS_REL=""
# https://git-scm.com/docs/githooks
HOOK_EVENTS=" applypatch-msg pre-applypatch post-applypatch pre-commit pre-merge-commit prepare-commit-msg commit-msg post-commit pre-rebase post-checkout post-merge pre-push pre-receive update proc-receive post-receive post-update reference-transaction push-to-checkout pre-auto-gc post-rewrite sendemail-validate fsmonitor-watchman p4-changelist p4-prepare-changelist p4-post-changelist p4-pre-submit post-index-change "

# https://git-scm.com/docs/git-config#Documentation/git-config.txt-hookltfriendly-namegtcommand
# and https://git-scm.com/docs/git-init#_template_directory
hook_config_key() {
  local k="${1,,}"
  [[ "$k" == core.hookspath || "$k" == hook.* || "$k" == include.path || "$k" == init.templatedir ]] && return 0
  [[ "$k" == includeif.* && "$k" == *.path ]]
}

# https://git-scm.com/docs/git-config
command_config_key() {
  case "$1" in
    core.sshcommand | core.pager | core.editor | core.askpass | core.gitproxy | core.alternaterefscommand | \
      sequence.editor | diff.external | credential.helper | gpg.program | gpg.ssh.defaultkeycommand | \
      uploadpack.packobjectshook | gc.recentobjectshook | interactive.difffilter | imap.tunnel | \
      instaweb.browser | instaweb.httpd | help.browser | web.browser | sendemail.tocmd | sendemail.cccmd | \
      sendemail.headercmd | sendemail.sendmailcmd) return 0 ;;
    diff.*.textconv | diff.*.command | merge.*.driver | filter.*.clean | filter.*.smudge | \
      filter.*.process | credential.*.helper | gpg.*.program | pager.* | remote.*.uploadpack | \
      remote.*.receivepack | remote.*.vcs | trailer.*.command | trailer.*.cmd | mergetool.*.cmd | \
      mergetool.*.path | difftool.*.cmd | difftool.*.path | browser.*.cmd | browser.*.path | man.*.cmd | \
      man.*.path | guitool.*.cmd | sendemail.*.tocmd | sendemail.*.cccmd | sendemail.*.headercmd | \
      sendemail.*.sendmailcmd) return 0 ;;
    *) return 1 ;;
  esac
}

# core.fsmonitor, alias.* and protocol.allow: https://git-scm.com/docs/git-config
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
    alias.* | submodule.*.update) [[ "$v" == '!'* || "$v" == '?' ]] ;;
    protocol.ext.allow) [[ "$v" != never ]] ;;
    protocol.allow) [[ "$v" == always || "$v" == '?' ]] ;;
    url.ext::*.insteadof | url.ext::*.pushinsteadof) return 0 ;;
    sendemail.smtpserver | sendemail.*.smtpserver) [[ "$v" == */* || "$v" == '?' ]] ;;
    *)
      command_config_key "$k" || return 1
      case "$v" in
        '' | true | false | yes | no | on | off | 0 | : | cat) return 1 ;;
        *) return 0 ;;
      esac
      ;;
  esac
}

# shellcheck disable=SC2034 # false-positive: read by block-no-verify.sh
CONFIG_SECTIONS_ERE='^(core|hook|include|init|sequence|diff|merge|filter|credential|gpg|pager|alias|remote|uploadpack|protocol|trailer|mergetool|difftool|browser|man|guitool|gc|interactive|imap|instaweb|help|web|sendemail|submodule|url)(\.|$)'
JUDGING_EMPTY=0
SEG_WORDS=()
HOME_REPOINT=0
SEG_HOME_REPOINT=0
# shellcheck disable=SC2034 # false-positive: filled by shell_c_words_to for block-no-verify.sh
SHELL_C_WORDS=()
declare -A ENV_CFG_KEYS=()
declare -A ENV_CFG_VALUES=()
# shellcheck disable=SC2034 # false-positive: set and read by block-no-verify.sh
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
  # https://git-scm.com/docs/git-clone#Documentation/git-clone.txt---configkeyvalue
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
      [[ "$kind" == inline && "$val" == /dev/null && "$SUBS_RUNNING_NO_COMMIT_OR_PUSH_HOOK" == *" $sub "* ]] && continue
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

config_params_judge() {
  local s="$1" k v t re="^[[:space:]]*'([^']*)'(='([^']*)')?(.*)$"
  [[ "$s" == *[\$\`]* ]] && return 0
  while [[ -n "${s//[[:space:]]/}" ]]; do
    if [[ "$s" =~ $re ]]; then
      if [[ -n "${BASH_REMATCH[2]}" ]]; then
        k="${BASH_REMATCH[1]}" v="${BASH_REMATCH[3]}"
      else
        t="${BASH_REMATCH[1]}"
        k="${t%%=*}" v=""
        [[ "$t" == *=* ]] && v="${t#*=}"
      fi
      s="${BASH_REMATCH[4]}"
    else
      s="${s#"${s%%[![:space:]]*}"}"
      t="${s%%[[:space:]]*}"
      s="${s#"$t"}"
      k="${t%%=*}" v=""
      [[ "$t" == *=* ]] && v="${t#*=}"
    fi
    hook_config_pair "$k" "$v" && return 0
  done
  return 1
}

env_config_pairs_check() {
  local n k v
  for n in "${!ENV_CFG_KEYS[@]}"; do
    k="${ENV_CFG_KEYS[$n]}"
    v="${ENV_CFG_VALUES[$n]-?}"
    [[ "$k" == *[\$\`]* ]] || hook_config_pair "$k" "$v" || continue
    block "config-env" \
      "BLOCKED: GIT_CONFIG_KEY_$n=$k hands git a hook key or a command it runs through the environment, so git runs it with no permission check. $HOOK_INSTALL_FIX"
  done
  return 0
}

env_assign_check() {
  local name="${1%%=*}" val="${1#*=}" uname
  uname="${name^^}"
  case "$uname" in
    GIT_CONFIG_KEY_[0-9]*)
      ENV_CFG_KEYS[${uname#GIT_CONFIG_KEY_}]="$val"
      return 0
      ;;
    GIT_CONFIG_VALUE_[0-9]*)
      ENV_CFG_VALUES[${uname#GIT_CONFIG_VALUE_}]="$val"
      return 0
      ;;
    GIT_CONFIG_PARAMETERS) config_params_judge "$val" || return 0 ;;
    LEFTHOOK_EXCLUDE)
      [[ "$val" == *[\$\`]* ]] || return 0
      block "lefthook-content-skip" \
        "BLOCKED: $name=$val sets LEFTHOOK_EXCLUDE from a value this hook cannot read, so it may drop a guardrails content scan. Spell the excluded jobs out. $LEFTHOOK_CONTENT_SKIP_MSG"
      ;;
    SKIP_PLUGIN_GIT_HOOKS)
      case "${val,,}" in
        '' | 0 | false) return 0 ;;
        *) ;;
      esac
      block "plugin-hook-skip" \
        "BLOCKED: $name=$val skips plugin git hooks via SKIP_PLUGIN_GIT_HOOKS. $BYPASS_FIX"
      ;;
    GIT_CONFIG_GLOBAL | GIT_CONFIG_SYSTEM | GIT_TEMPLATE_DIR | HOME | XDG_CONFIG_HOME)
      [[ "$uname" == GIT_CONFIG_* ]] &&
        [[ "$val" == /dev/null || "$val" == "\${$uname:-/dev/null}" || "$val" == "\${$uname-/dev/null}" ]] && return 0
      if [[ "${2:-}" == segment ]]; then
        SEG_HOME_REPOINT=1
      else
        # shellcheck disable=SC2034 # false-positive: read by block-no-verify.sh
        HOME_REPOINT=1
      fi
      return 0
      ;;
    *) return 0 ;;
  esac
  block "config-env" \
    "BLOCKED: $name=$val hands git a hook key, a command or another config file through the environment, so git runs it with no permission check. $HOOK_INSTALL_FIX"
}

env_config_check() {
  local -a w=("$@")
  local i=0 j n=$# scope=segment
  # shellcheck disable=SC2034 # false-positive: read by block-no-verify.sh
  SEG_HOME_REPOINT=0
  while ((i < n)) && [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do
    ((i++))
  done
  ((i < n)) || scope=carry
  for ((j = 0; j < i; j++)); do env_assign_check "${w[j]}" "$scope"; done
  ((i < n)) || return 0
  case "${w[i]##*/}" in
    export | declare | typeset | readonly | local)
      for ((i++; i < n; i++)); do
        [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] && env_assign_check "${w[i]}" carry
      done
      ;;
    env | sudo)
      local -a assigns=()
      local vf=' -u -C --unset --chdir '
      [[ "${w[i]##*/}" == sudo ]] && vf=' -u -g -C -D -h -p -r -t -T -U '
      scope=carry
      for ((i++; i < n; i++)); do
        if [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
          assigns+=("${w[i]}")
        elif [[ "$vf" == *" ${w[i]} "* ]]; then
          ((i++))
        elif [[ "${w[i]}" != -* ]]; then
          scope=segment
          break
        fi
      done
      for j in ${assigns[@]+"${assigns[@]}"}; do env_assign_check "$j" "$scope"; done
      ;;
    *) ;;
  esac
  return 0
}

shell_c_words_to() {
  local -n _scw="$1"
  local -a w=("${@:2}")
  local i=0 n=$((${#w[@]}))
  while ((i < n)) && [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do ((i++)); done
  if ((i < n)) && [[ "${w[i]##*/}" == env ]]; then
    ((i++))
    while ((i < n)); do
      case "${w[i]}" in
        -u | -C | --unset | --chdir) ((i += 2)) ;;
        --)
          ((i++))
          break
          ;;
        -*) ((i++)) ;;
        *=*) ((i++)) ;;
        *) break ;;
      esac
    done
  fi
  _scw=("${w[@]:i}")
}

pwsh_runs_git() {
  local -a w=("$@")
  local b a seen=0
  ((${#w[@]})) || return 1
  b="${w[0]##*/}"
  b="${b,,}"
  case "${b%.exe}" in
    pwsh | powershell) ;;
    *) return 1 ;;
  esac
  for a in "${w[@]:1}"; do
    if ((seen)); then
      [[ "${a,,}" =~ (^|[^[:alnum:]_.-])git(\.exe)?([[:space:]\;]|$) ]] && return 0
    elif [[ "${a,,}" == -c || "${a,,}" == -command || "${a,,}" == -com* ]]; then
      seen=1
    fi
  done
  return 1
}

path_normalize_to() {
  local -n _norm="$1"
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
  _norm="/${out[*]}"
}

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
  REPO_HOOKS_REL="${REPO_HOOKS_DIR#"$top"/}"
  return 0
}

# shellcheck disable=SC2053 # false-positive: the unquoted right side is the glob under test, matched as a pattern
glob_git_path() {
  local g="$1" i parent pre="" c
  local -a comps=()
  [[ "$g" == *[\*\?\[\{]* ]] || return 1
  [[ "$g" =~ (^|/)\.(githooks|husky)(/|$) || "$g" =~ (^|/)\.?gitconf || "$g" =~ (^|/)\.config/git(/|$) ]] && return 0
  IFS=/ read -ra comps <<<"$g"
  for ((i = 0; i < ${#comps[@]}; i++)); do
    c="${comps[i]}"
    [[ "$c" == .git || "$c" == *?.git || ("$c" == .* && .git == $c) ]] && return 0
    if [[ "$c" == hooks || ("$c" == *[\*\?\[]* && hooks == $c) ]]; then
      parent="${pre%/}"
      ((i)) || parent="${CD_PREFIX:-.}"
      [[ "$parent" == *[\*\?\[\{]* || "$parent" == *.git ]] && return 0
      [[ "$parent" != *[\$\`]* && -f "$parent/HEAD" && -d "$parent/objects" ]] && return 0
    fi
    pre+="$c/"
  done
  return 1
}

cd_resolve_to() {
  local __cr_p="${2//\\//}"
  [[ "$__cr_p" == \~ ]] && __cr_p="$HOME"
  [[ "$__cr_p" == \~/* ]] && __cr_p="$HOME/${__cr_p#\~/}"
  if [[ "$__cr_p" != /* && "$__cr_p" != [\$\`]* ]]; then
    [[ "$CD_PREFIX" == "$CD_UNKNOWN" ]] && return 1
    [[ -n "$CD_PREFIX" ]] && __cr_p="$CD_PREFIX/${__cr_p#./}"
  fi
  printf -v "$1" '%s' "$__cr_p"
}

path_kind_to() {
  local -n _pk="$1"
  local p="${2//\\//}" lc gd dyn=0
  _pk=""
  [[ -n "$p" ]] || return 0
  lc="${p,,}"
  local g="$lc"
  while [[ "$g" =~ \$\{[^\}]*\} ]]; do g="${g/"${BASH_REMATCH[0]}"/}"; done
  if glob_git_path "$g"; then
    _pk=glob
    return 0
  fi
  if ! cd_resolve_to p "$p"; then
    if [[ "$lc" =~ (^|/)hooks(/|$) || "$HOOK_EVENTS" == *" ${lc##*/} "* ]]; then
      _pk=hooks
    elif [[ "$lc" =~ (^|/)config(\.worktree)?$ ]]; then
      _pk=config
    fi
    return 0
  fi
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

cd_track() {
  cd_resolve_to CD_PREFIX "$1" || return 0
}

write_target() {
  local kind shown="${2:-$1}"
  ((JUDGING_EMPTY)) && empty_write_check "$1"
  path_kind_to kind "$1"
  case "$kind" in
    hooks)
      block "hooks-dir-write" \
        "BLOCKED: this command writes into a git hooks directory ($shown). Git runs what lands there on a later commit, merge or checkout, with no permission check. $HOOK_INSTALL_FIX"
      ;;
    config)
      block "git-config-write" \
        "BLOCKED: this command writes a git config file ($shown) from the shell, which can set core.hooksPath, hook.<name>.command or another command key unseen. Use git config, which this hook checks, or ask the user."
      ;;
    glob)
      block "hooks-dir-write" \
        "BLOCKED: this command writes to a glob or brace pattern ($shown) that may expand into a git hooks directory or config file. Spell the path out."
      ;;
    *) ;;
  esac
}

empty_write_check() {
  [[ -z "$1" ]] || empty_write_is_safe "$1" ||
    block "hooks-dir-write" \
      "BLOCKED: if mktemp fails, its variable is empty and this command writes to $1, which this hook cannot tell from a git hooks directory. Write the variable as \"\${NAME:?}\", which stops the command when it is empty. $HOOK_INSTALL_FIX"
}

source_scope() {
  # shellcheck source=block-no-verify-scope.sh
  source "$_HOOK_SELF/block-no-verify-scope.sh" 2>/dev/null
}

require_scope() {
  source_scope || block "program-unreadable" \
    "BLOCKED: block-no-verify-scope.sh cannot be read beside block-no-verify-install.sh, so this hook cannot check a command that runs another command or a program. Install the plugin again."
}

require_inplace() {
  # shellcheck source=block-no-verify-inplace.sh
  source "$_HOOK_SELF/block-no-verify-inplace.sh" 2>/dev/null || block "program-unreadable" \
    "BLOCKED: block-no-verify-inplace.sh cannot be read beside block-no-verify-install.sh, so this hook cannot check an in-place edit. Install the plugin again."
}

SHELL_TEXT="" SHELL_OUTER=""
PS_TEXT=0
shell_text_segments() {
  # shellcheck disable=SC2034 # false-positive: read by block-no-verify-scope.sh
  local SHELL_OUTER="$SHELL_OUTER${SHELL_TEXT:-$COMMAND}"$'\n' SHELL_TEXT="$1" PS_TEXT=0
  hook::bash_parse_segments "$1" "$2"
}

launched_code_check() {
  local cmd="$1" text="${SHELL_TEXT:-$COMMAND}"
  shift
  case "$cmd" in
    python* | node | nodejs | deno | bun | ruby | perl | awk | gawk | mawk | nawk | php | pwsh | powershell)
      require_scope
      if program_writes_hooks program "$text" || outer_script_writes_hooks; then
        block "hooks-dir-write" \
          "BLOCKED: this command hands $cmd a program that writes into a git hooks directory. Git runs what lands there on a later commit, merge or checkout, with no permission check. $HOOK_INSTALL_FIX"
      fi
      [[ "$cmd" != pwsh && "$cmd" != powershell ]] || pwsh_code_check "$text" "$@"
      ;;
    xargs) require_scope && xargs_check "$text" "$@" ;;
    find) require_scope && find_check "$text" "$@" ;;
    *) ;;
  esac
  return 0
}

# https://www.gnu.org/software/coreutils/manual/html_node/Target-directory.html and https://download.samba.org/pub/rsync/rsync.1
copy_family_check() {
  local cmd="$1" a i c j short long tdir="" value had=0 last blanket=""
  local -a args=("${@:2}") ops=()
  case "$cmd" in
    install)
      short=tSmog
      long=' --target-directory --suffix --mode --owner --group --strip-program '
      ;;
    rsync)
      short=eTfB
      long=' --rsh --exclude --include --exclude-from --include-from --filter --files-from --rsync-path --log-file --log-file-format --partial-dir --temp-dir --compare-dest --copy-dest --link-dest --backup-dir --suffix --chmod --chown --usermap --groupmap --timeout --contimeout --port --password-file --bwlimit --max-size --min-size --max-delete --block-size --out-format --iconv --info --debug --skip-compress --modify-window --checksum-choice --compress-choice --sockopts '
      ;;
    *)
      short=tS
      long=' --target-directory --suffix '
      ;;
  esac
  for ((i = 0; i < ${#args[@]}; i++)); do
    a="${args[i]}"
    if ((had)); then
      ops+=("$a")
    elif [[ "$a" == -- ]]; then
      had=1
    elif [[ "$a" == --*=* ]]; then
      [[ "${a%%=*}" == --target-directory && "$cmd" != rsync ]] && tdir="${a#*=}"
    elif [[ "$a" == --* ]]; then
      [[ "$a" == --recursive || "$a" == --archive ]] && blanket=--blanket
      if [[ "$long" == *" $a "* ]]; then
        [[ "$a" == --target-directory && "$cmd" != rsync ]] && tdir="${args[i + 1]-}"
        ((i++))
      fi
    elif [[ "$a" =~ ^-[A-Za-z0-9]+$ ]]; then
      for ((j = 1; j < ${#a}; j++)); do
        c="${a:j:1}"
        [[ "$c" == [rRa] && ("$cmd" == cp || "$cmd" == rsync) ]] && blanket=--blanket
        [[ "$short" == *"$c"* ]] || continue
        value="${a:j+1}"
        if [[ -z "$value" ]]; then
          value="${args[i + 1]-}"
          ((i++))
        fi
        [[ "$c" == t && "$cmd" != rsync ]] && tdir="$value"
        break
      done
    elif [[ "$a" == -?* ]]; then
      :
    else
      ops+=("$a")
    fi
  done
  if [[ -n "$tdir" ]]; then
    [[ "$cmd" == ln ]] && for a in ${ops[@]+"${ops[@]}"}; do write_target "$a"; done
    write_dir_target ${blanket:+"$blanket"} "$tdir" ${ops[@]+"${ops[@]}"}
  elif ((${#ops[@]} == 1)); then
    [[ "$cmd" == ln ]] && write_target "${ops[0]}" && write_target "./${ops[0]##*/}"
  elif ((${#ops[@]} > 1)); then
    last="${ops[${#ops[@]} - 1]}"
    [[ "$cmd" == ln ]] && for a in "${ops[@]:0:${#ops[@]}-1}"; do write_target "$a"; done
    if ((${#ops[@]} > 2)) || [[ "$last" == */ ]] || ! dest_is_file "$last"; then
      write_dir_target ${blanket:+"$blanket"} "$last" "${ops[@]:0:${#ops[@]}-1}"
    elif [[ -n "$blanket" ]]; then
      write_dir_target --blanket "$last"
    else
      write_target "$last"
    fi
  fi
  return 0
}

dest_is_file() {
  local p="${1//\\//}"
  [[ "$p" == \~ ]] && p="$HOME"
  [[ "$p" == \~/* ]] && p="$HOME/${p#\~/}"
  [[ "$p" == *[\$\`]* || "$CD_PREFIX" == "$CD_UNKNOWN" && "$p" != /* ]] && return 1
  [[ "$p" == /* || -z "$CD_PREFIX" ]] || p="$CD_PREFIX/$p"
  [[ ! -d "$p" ]]
}

# https://www.gnu.org/software/tar/manual/html_section/Operations.html
tar_extracts() {
  local a other=0 first=1
  for a; do
    case "$a" in
      --extract | --get) return 0 ;;
      --create | --list | --append | --update | --diff | --compare | --delete | --catenate | --concatenate) other=1 ;;
      --*) ;;
      -*)
        [[ "$a" =~ ^-[A-Za-z0-9]+$ ]] || continue
        [[ "$a" == *x* ]] && return 0
        [[ "$a" == *[ctrudA]* ]] && other=1
        ;;
      *)
        if ((first)) && [[ "$a" =~ ^[A-Za-z]+$ ]]; then
          [[ "$a" == *x* ]] && return 0
          [[ "$a" == *[ctrudA]* ]] && other=1
        fi
        ;;
    esac
    first=0
  done
  ((! other))
}

write_dir_target() {
  local d s t kind blanket=0 bound fix
  local -a targets=()
  [[ "${1:-}" == --blanket ]] && blanket=1 && shift
  d="$1"
  shift
  if ((JUDGING_EMPTY)); then
    [[ -n "$d" ]] || return 0
    empty_write_check "$d"
  fi
  targets=("$d")
  ((blanket)) && targets+=("$d/hooks/x" "$d/config")
  for s; do
    s="${s%/}"
    targets+=("$d/${s##*/}")
  done
  for t in "${targets[@]}"; do
    path_kind_to kind "$t"
    [[ -n "$kind" ]] || continue
    if [[ "$d" == '$'* && "$TOOL_NAME" != PowerShell ]] && source_scope && bound_dir_to bound "$d"; then
      set -- "$bound" "$@"
      ((blanket)) && set -- --blanket "$@"
      write_dir_target "$@"
      return
    fi
    if [[ "$d" =~ ^\$([A-Za-z_][A-Za-z0-9_]*|\{[^/}]*\})/*$ ]]; then
      fix="Set the variable once in the same command, to a literal path or to \$(mktemp -d), outside any git directory, and run nothing but mkdir on that folder before the write."
      [[ "$TOOL_NAME" == PowerShell ]] && fix="Spell the destination out as a literal path outside any git directory."
      block "hooks-dir-write" \
        "BLOCKED: this command writes files into $d, a folder this hook cannot tell from a git directory, whose hooks git runs with no permission check. $fix $HOOK_INSTALL_FIX"
    fi
    write_target "$t" "$d"
  done
}

launcher_args_to() {
  local -n _launched="$1"
  local a vf
  shift
  while (($#)); do
    if [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
      shift
      continue
    fi
    a="${1##*/}"
    case "$a" in
      sudo) vf=' -u -g -C -D -h -p -r -t -R -T -U --user --group --close-from --chdir --host --prompt --role --type --chroot --command-timeout --other-user ' ;;
      doas) vf=' -u -C ' ;;
      env) vf=' -u -C --unset --chdir ' ;;
      nice) vf=' -n --adjustment ' ;;
      exec) vf=' -a ' ;;
      time) vf=' -f -o --format --output ' ;;
      stdbuf) vf=' -i -o -e --input --output --error ' ;;
      ionice) vf=' -c -n -p --class --classdata --pid ' ;;
      timeout) vf=' -s -k --signal --kill-after ' ;;
      command | nohup | builtin) vf=' ' ;;
      *) break ;;
    esac
    shift
    while [[ "${1-}" == -* ]]; do
      if [[ "$1" == -- ]]; then
        shift
        break
      elif [[ "$a" == env && ("$1" =~ ^-[iv0]*S(.*)$ || "$1" =~ ^--split-string(=.*)?$) ]]; then
        hook::env_s_split "${BASH_REMATCH[1]#=}"
        [[ -n "${BASH_REMATCH[1]}" ]] || { hook::env_s_split "${2-}" && shift $(($# > 1)); }
        shift
        set -- ${HOOK_ENV_S_WORDS[@]+"${HOOK_ENV_S_WORDS[@]}"} "$@"
      elif [[ "$vf" == *" $1 "* ]]; then
        [[ "$a" == time && ("$1" == -o || "$1" == --output) ]] && write_target "${2-}"
        shift $(($# > 1 ? 2 : 1))
      else
        shift
      fi
    done
    [[ "$a" != timeout ]] || shift $(($# > 0))
  done
  _launched=("$@")
}

file_write_check() {
  local -a w=() args=()
  local i cmd a inplace=0 kind
  SEG_WORDS=("$@")
  for i in "${!HOOK_SEG_REDIR_OP[@]}"; do
    case "${HOOK_SEG_REDIR_OP[i]}" in
      '>' | '>>' | '>|' | '<>') write_target "${HOOK_SEG_REDIR_TARGET[i]}" ;;
      '>&') [[ "${HOOK_SEG_REDIR_TARGET[i]}" =~ ^([0-9]+|-)$ ]] || write_target "${HOOK_SEG_REDIR_TARGET[i]}" ;;
      *) ;;
    esac
  done
  launcher_args_to w "$@"
  ((${#w[@]})) || return 0
  cmd="${w[0]##*/}"
  cmd="${cmd,,}"
  cmd="${cmd%.exe}"
  args=("${w[@]:1}")
  launched_code_check "$cmd" ${args[@]+"${args[@]}"}
  case "$cmd" in
    cd | pushd | popd)
      kind=""
      [[ "$cmd" == popd ]] && kind=unknown
      i=0
      while [[ -z "$kind" ]] && ((i < ${#args[@]})); do
        a="${args[i]}"
        case "$a" in
          --) kind="${args[i + 1]:-home}" ;;
          - | [+-][0-9]*) kind=unknown ;;
          -*) ;;
          *) kind="$a" ;;
        esac
        ((i++))
      done
      case "$kind" in
        '' | home) cd_track "$HOME" ;;
        unknown) CD_PREFIX="$CD_UNKNOWN" ;;
        *) cd_track "$kind" ;;
      esac
      ;;
    tee | chmod)
      for a in ${args[@]+"${args[@]}"}; do
        [[ "$a" == -* && "$cmd" == tee ]] && continue
        write_target "$a"
      done
      ;;
    cp | mv | install | ln | rsync)
      copy_family_check "$cmd" ${args[@]+"${args[@]}"}
      ;;
    tar | unzip | bsdtar)
      [[ "$cmd" == unzip ]] || tar_extracts ${args[@]+"${args[@]}"} || return 0
      for ((i = 0; i < ${#args[@]}; i++)); do
        a="${args[i]}"
        case "$a" in
          -C | --directory) write_dir_target --blanket "${args[i + 1]-}" ;;
          -d) [[ "$cmd" == unzip ]] && write_dir_target --blanket "${args[i + 1]-}" ;;
          --directory=*) write_dir_target --blanket "${a#*=}" ;;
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
      require_inplace
      inplace_targets "$cmd" ${args[@]+"${args[@]}"}
      ;;
    awk | gawk)
      require_inplace
      inplace_awk_targets ${args[@]+"${args[@]}"}
      ;;
    curl | wget)
      # https://curl.se/docs/manpage.html#-o and https://www.gnu.org/software/wget/manual/wget.html#Download-Options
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

ps_write_check() {
  local text="${1//$'\r'/ }" t and=' && '
  local -a st=()
  text="${text//$'\n'/ ; }"
  ps_tokens "${text//&&/"$and"}"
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
  local -a a=("$@") pos=() paths=() names=() values=() words=()
  local i t n cmd want="" dest="" p blanket=""
  local redir_re='^[0-9*]?[>][>]?$' redir_to_re='^[0-9*]?[>][>]?([^&].*)$' redir_any_re='^[0-9*]?[>]'
  for ((i = 0; i < ${#a[@]}; i++)); do
    t="${a[i]}"
    if [[ "$t" =~ $redir_re ]]; then
      p="${a[i + 1]-}"
      write_target "${p//[\'\"]/}"
    elif [[ "$t" =~ $redir_to_re ]]; then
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
  for ((i = 1; i < ${#a[@]}; i++)); do
    t="${a[i]//[\'\"]/}"
    [[ "$t" =~ $redir_any_re ]] && {
      [[ "$t" =~ $redir_re ]] && ((i++))
      continue
    }
    case "${a[i]}" in
      \'*\' | \"*\") words+=("${a[i]:1:${#a[i]}-2}") ;;
      *) words+=("$t") ;;
    esac
    if [[ -z "$want" ]]; then
      if ! [[ "$t" =~ ^-([A-Za-z]+)(:(.*))?$ ]]; then
        pos+=("$t")
        continue
      fi
      n="${BASH_REMATCH[1],,}"
      case "$n" in
        pa* | li* | lp | ps* | fi | fil | filep*) want=path ;;
        des* | outf*) want=dest ;;
        n | ne*) [[ "$cmd" != @(rename-item|rni|ren|new-item|ni) ]] || want=name ;;
        na*) want=name ;;
        ta* | va*) want=value ;;
        en* | it* | ty* | del* | wi* | st* | filt* | inc* | exc* | cr*) want=skip ;;
        rec*) blanket=--blanket ;;
        *) ;;
      esac
      [[ -n "$want" && -n "${BASH_REMATCH[2]}" ]] || continue
      t="${BASH_REMATCH[3]}"
    fi
    case "$want" in
      path) paths+=("$t") ;;
      dest) dest="$t" ;;
      name) names+=("$t") ;;
      value) values+=("$t") ;;
      *) ;;
    esac
    want=""
  done
  if ((PS_TEXT)) && [[ "$cmd" != @(cd|chdir|pushd|popd) ]] && names_git_path "$SHELL_TEXT"; then
    [[ "$cmd" != @(start-process|saps|start|invoke-expression|iex) ]] || launched_unread "the $cmd command"
    launched_words_check "$cmd" ${words[@]+"${words[@]}"}
  else
    launched_code_check "$cmd" ${words[@]+"${words[@]}"}
  fi
  case "$cmd" in
    set-location | sl | cd | chdir | push-location | pushd)
      p="${paths[0]:-${pos[0]:-}}"
      [[ -n "$p" ]] && cd_track "$p"
      ;;
    set-content | sc | add-content | ac | out-file | tee-object | tee)
      for p in ${paths[@]+"${paths[@]}"} "${pos[0]:-}"; do write_target "$p"; done
      ;;
    rename-item | rni | ren)
      p="${paths[0]:-${pos[0]:-}}"
      [[ -z "$p" ]] || { require_scope && ps_rename_check "$p" "${names[0]:-${pos[${#paths[@]} ? 0 : 1]:-}}"; }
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
      [[ -n "$dest" ]] && write_dir_target ${blanket:+"$blanket"} "$dest" ${p:+"$p"}
      ;;
    invoke-webrequest | iwr | invoke-restmethod | irm | curl | wget) write_target "$dest" ;;
    expand-archive)
      [[ -n "$dest" ]] || { ((${#paths[@]})) && dest="${pos[0]:-}" || dest="${pos[1]:-}"; }
      [[ -z "$dest" ]] || { require_scope && ps_expand_check "$dest"; }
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
  local runs_git=0
  [[ "$scan" =~ (^|[^[:alnum:]_.-])git(\.exe)?([[:space:]]|$) ]] && runs_git=1
  head='\$(\{env:|env:)(home|xdg_config_home|git_template_dir)\}?[[:space:]]*='
  [[ "$scan" =~ $head ]] && ((runs_git)) && return 0
  ps_env_config_values_judge "$scan" "$lc" && return 0
  head='\$(\{env:|env:)git_config_(global|system)\}?[[:space:]]*='
  if ((runs_git)) && [[ "$scan" =~ $head && "$lc" =~ ${head}[[:space:]]*${q}([^\'\"\;[:space:]]*) ]]; then
    [[ "${BASH_REMATCH[3]}" != /dev/null ]] && return 0
  fi
  [[ "$scan" == *setenvironmentvariable* ]] || return 1
  sev=$'setenvironmentvariable\\([[:space:]]*[\'"]git_'
  if [[ "$lc" =~ ${sev}config_key_[0-9]+[\'\"][[:space:]]*,[[:space:]]*[\'\"]([^\'\"]*)[\'\"] ]]; then
    [[ "${BASH_REMATCH[1]}" == *[\$\`]* ]] && return 0
    hook_config_pair "${BASH_REMATCH[1]}" "?" && return 0
  fi
  if [[ "$lc" =~ ${sev}config_parameters[\'\"][[:space:]]*,[[:space:]]*\"([^\"]*)\" ]]; then
    config_params_judge "${BASH_REMATCH[1]}" && return 0
  fi
  ((runs_git)) && [[ "$lc" =~ ${sev}(config_global|config_system|template_dir)[\'\"] ]]
}

ps_env_config_values_judge() {
  local scan="$1" rest="$2" n v k
  local -A ps_keys=() ps_vals=()
  local re=$'\\$(\\{env:|env:)git_config_(key|value)_([0-9]+)\\}?[[:space:]]*=[[:space:]]*(\'([^\']*)\'|"([^"]*)"|([^;[:space:]]*))'
  local pre=$'\\$(\\{env:|env:)git_config_parameters\\}?[[:space:]]*=[[:space:]]*("([^"]*)"|\'(([^\']|\'\')*)\'|([^;[:space:]]*))'
  if [[ "$scan" =~ \$(\{env:|env:)git_config_parameters && "$rest" =~ $pre ]]; then
    v="${BASH_REMATCH[3]}${BASH_REMATCH[4]//\'\'/\'}${BASH_REMATCH[6]}"
    config_params_judge "$v" && return 0
  fi
  [[ "$scan" =~ \$(\{env:|env:)git_config_key_ ]] || return 1
  while [[ "$rest" =~ $re ]]; do
    v="${BASH_REMATCH[5]}${BASH_REMATCH[6]}${BASH_REMATCH[7]}"
    if [[ "${BASH_REMATCH[2]}" == key ]]; then
      ps_keys[${BASH_REMATCH[3]}]="$v"
    else
      ps_vals[${BASH_REMATCH[3]}]="$v"
    fi
    rest="${rest#*"${BASH_REMATCH[0]}"}"
  done
  for n in "${!ps_keys[@]}"; do
    k="${ps_keys[$n]}"
    [[ "$k" == *[\$\`]* ]] && return 0
    hook_config_pair "$k" "${ps_vals[$n]-?}" && return 0
  done
  return 1
}
