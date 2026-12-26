#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] || source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-no-verify PreToolUse open 0 2
# shellcheck source=hook-json.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-git.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-git.sh" || exit 70
# shellcheck source=hook-shell-words.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-shell-words.sh" || exit 70
# shellcheck source=hook-bash-parse.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-bash-parse.sh" || exit 70
# shellcheck source=hook-stdin.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-output.sh" || exit 70
# shellcheck source=hook-telemetry.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-telemetry.sh" || exit 70
# shellcheck source=hook-git-parse.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-git-parse.sh" || exit 70
# shellcheck source=lefthook-content-skip.sh
source "$_HOOK_SELF/lefthook-content-skip.sh" || exit 70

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

HM_ALT=""
IFS=',' read -ra _hm_list <<<"${CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_HOOK_MANAGER_PREFIXES:-lefthook,husky,pre_commit,simple_git_hooks}"
for _hm in "${_hm_list[@]}"; do
  _hm="${_hm//[^a-zA-Z0-9_]/}"
  _hm="${_hm,,}"
  [[ -n "$_hm" ]] && HM_ALT="${HM_ALT:+$HM_ALT|}$_hm"
done
[[ -n "$HM_ALT" ]] || HM_ALT="lefthook"

PS_HM_ENV_DISABLED=0
declare -A HM_ENV_CARRY_MAP=()
declare -A HM_ENV_SHELL_MAP=()
declare -A SEG_HM_MAP=()
SKIP_ENV_CARRY=""
SKIP_ENV_SHELL=""
SKIP_EXPORTED=0
ALLEXPORT=0
SEG_SKIP_ENV=""
SEG_SKIP_SET=0
SEG_ENV_CLEAR=0

emit_tel() { guard::emit_subject_tel block-no-verify "$@"; }

block() {
  local form="$1"
  shift
  (($#)) && printf '%s\n' "$@" >&2
  emit_tel "blocked" "$form"
  exit 2
}

BYPASS_FIX="Fix what the hook reports instead."
HOOK_INSTALL_FIX="Install hooks with the repository's hook manager (lefthook install) or ask the user to."

# shellcheck source=block-no-verify-install.sh
source "$_HOOK_SELF/block-no-verify-install.sh" || exit 70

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
      local BNV_SCRIPT="${v:1}"
      hook::bash_parse_segments "${v:1}" alias_recheck_shell
    else
      hook::bash_parse_segments "git $v" alias_recheck
    fi
    ((ALIAS_DEPTH--))
  done
}

alias_recheck() {
  check_segment "${ALIAS_HEAD[@]}" "${@:2}" ${ALIAS_TAIL[@]+"${ALIAS_TAIL[@]}"}
}

alias_recheck_shell() {
  check_segment "$@" ${ALIAS_TAIL[@]+"${ALIAS_TAIL[@]}"}
}

_env_key() {
  case "${OSTYPE:-}" in
    msys* | cygwin*) printf -v "$1" '%s' "${2^^}" ;;
    *) printf -v "$1" '%s' "$2" ;;
  esac
}

env_assign_check() {
  local name="${1%%=*}" val="${1#*=}" uname ek
  uname="${name^^}"
  _env_key ek "$name"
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
    SKIP)
      [[ "$ek" == SKIP ]] || return 0
      if [[ "${2:-}" == segment ]]; then
        SEG_SKIP_SET=1
        SEG_SKIP_ENV="${val:+$1}"
      else
        SKIP_ENV_SHELL="${val:+$1}"
        if [[ "${2:-}" == export ]] || ((ALLEXPORT || SKIP_EXPORTED)); then
          SKIP_EXPORTED=1
          SKIP_ENV_CARRY="${val:+$1}"
        fi
      fi
      return 0
      ;;
    GIT_CONFIG_GLOBAL | GIT_CONFIG_SYSTEM | GIT_TEMPLATE_DIR | HOME | XDG_CONFIG_HOME)
      [[ "$uname" == GIT_CONFIG_* ]] &&
        [[ "$val" == /dev/null || "$val" == "\${$uname:-/dev/null}" || "$val" == "\${$uname-/dev/null}" ]] && return 0
      if [[ "${2:-}" == segment ]]; then
        SEG_HOME_REPOINT=1
      else
        # shellcheck disable=SC2034 # false-positive: read by block-no-verify-install.sh and block-no-verify-scope.sh
        HOME_REPOINT=1
      fi
      return 0
      ;;
    TMPDIR)
      if [[ "${2:-}" == segment ]]; then
        SEG_TMPDIR_REPOINT=1
      else
        # shellcheck disable=SC2034 # false-positive: read by block-no-verify-scope.sh
        TMPDIR_REPOINT=1
      fi
      return 0
      ;;
    *)
      if [[ "${name,,}" =~ ^(${HM_ALT})[_a-z0-9]*$ ]]; then
        local _hm_v=""
        [[ "${val,,}" == 0 || "${val,,}" == false ]] && _hm_v="$1"
        if [[ "${2:-}" == segment ]]; then
          SEG_HM_MAP[$ek]="$_hm_v"
        else
          HM_ENV_SHELL_MAP[$ek]="$_hm_v"
          if [[ "${2:-}" == export ]] || ((ALLEXPORT)) || [[ -v "HM_ENV_CARRY_MAP[$ek]" ]]; then
            HM_ENV_CARRY_MAP[$ek]="$_hm_v"
          fi
        fi
      fi
      return 0
      ;;
  esac
  block "config-env" \
    "BLOCKED: $name=$val hands git a hook key, a command or another config file through the environment, so git runs it with no permission check. $HOOK_INSTALL_FIX"
}

env_unset_segment() {
  local ek
  _env_key ek "$1"
  if [[ "$ek" == SKIP ]]; then
    SEG_SKIP_SET=1
    SEG_SKIP_ENV=""
  elif [[ "${1,,}" =~ ^(${HM_ALT})[_a-z0-9]*$ ]]; then
    SEG_HM_MAP[$ek]=""
  fi
}

_env_promote_export() {
  local ek
  _env_key ek "$1"
  if [[ "$ek" == SKIP ]]; then
    SKIP_EXPORTED=1
    SKIP_ENV_CARRY="$SKIP_ENV_SHELL"
  elif [[ "${1,,}" =~ ^(${HM_ALT})[_a-z0-9]*$ ]]; then
    HM_ENV_CARRY_MAP[$ek]="${HM_ENV_SHELL_MAP[$ek]:-}"
  fi
}

_env_unexport() {
  local ek
  _env_key ek "$1"
  if [[ "$ek" == SKIP ]]; then
    SKIP_EXPORTED=0
    SKIP_ENV_CARRY=""
  elif [[ "${1,,}" =~ ^(${HM_ALT})[_a-z0-9]*$ ]]; then
    unset "HM_ENV_CARRY_MAP[$ek]"
  fi
}

env_config_check() {
  local -a w=("$@")
  local i=0 j n=$# scope=segment
  SEG_HOME_REPOINT=0 SEG_TMPDIR_REPOINT=0 SEG_SKIP_ENV="" SEG_SKIP_SET=0 SEG_ENV_CLEAR=0
  SEG_HM_MAP=()
  while ((i < n)) && [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do ((i++)); done
  ((i < n)) || scope=shell
  for ((j = 0; j < i; j++)); do env_assign_check "${w[j]}" "$scope"; done
  ((i < n)) || return 0
  case "${w[i]##*/}" in
    export)
      local _exp_un=0 _exp_flags=1
      for ((i++; i < n; i++)); do
        if ((_exp_flags)) && [[ "${w[i]}" == -- ]]; then
          _exp_flags=0
          continue
        elif ((_exp_flags)) && [[ "${w[i]}" == -* ]]; then
          [[ "${w[i]}" == *n* ]] && _exp_un=1
          continue
        fi
        _exp_flags=0
        if ((_exp_un)); then
          if [[ "${w[i]}" =~ ^([A-Za-z_][A-Za-z0-9_]*)= ]]; then
            _env_unexport "${BASH_REMATCH[1]}"
            env_assign_check "${w[i]}" shell
          elif [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
            _env_unexport "${w[i]}"
          fi
        elif [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
          env_assign_check "${w[i]}" export
        elif [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
          _env_promote_export "${w[i]}"
        fi
      done
      ;;
    declare | typeset | readonly | local)
      local _dec_sc=shell _dec_un=0 _dec_flags=1
      for ((i++; i < n; i++)); do
        if ((_dec_flags)) && [[ "${w[i]}" == -- ]]; then
          _dec_flags=0
          continue
        elif ((_dec_flags)) && [[ "${w[i]}" == [-+]* ]]; then
          [[ "${w[i]}" == -*x* ]] && _dec_sc="export" _dec_un=0
          [[ "${w[i]}" == +*x* ]] && _dec_sc="shell" _dec_un=1
          continue
        fi
        _dec_flags=0
        if ((_dec_un)); then
          if [[ "${w[i]}" =~ ^([A-Za-z_][A-Za-z0-9_]*)= ]]; then
            _env_unexport "${BASH_REMATCH[1]}"
            env_assign_check "${w[i]}" shell
          elif [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
            _env_unexport "${w[i]}"
          fi
        elif [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
          env_assign_check "${w[i]}" "$_dec_sc"
        elif [[ "$_dec_sc" == export && "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
          _env_promote_export "${w[i]}"
        fi
      done
      ;;
    set)
      for ((i++; i < n; i++)); do
        case "${w[i]}" in
          -a) ALLEXPORT=1 ;;
          +a) ALLEXPORT=0 ;;
          -o) [[ "${w[i + 1]:-}" == allexport ]] && ALLEXPORT=1 && ((i++)) ;;
          +o) [[ "${w[i + 1]:-}" == allexport ]] && ALLEXPORT=0 && ((i++)) ;;
          *) ;;
        esac
      done
      ;;
    unset)
      local _u _unset_fn=0 _unset_flags=1
      for ((i++; i < n; i++)); do
        if ((_unset_flags)) && [[ "${w[i]}" == -- ]]; then
          _unset_flags=0
          continue
        elif ((_unset_flags)) && [[ "${w[i]}" == -* ]]; then
          [[ "${w[i]}" == *f* ]] && _unset_fn=1
          [[ "${w[i]}" == *v* ]] && _unset_fn=0
          continue
        fi
        _unset_flags=0
        ((_unset_fn)) && continue
        _env_key _u "${w[i]}"
        if [[ "$_u" == SKIP ]]; then
          SKIP_ENV_CARRY="" SKIP_ENV_SHELL="" SKIP_EXPORTED=0
        elif [[ "${w[i],,}" =~ ^(${HM_ALT})[_a-z0-9]*$ ]]; then
          unset "HM_ENV_CARRY_MAP[$_u]" "HM_ENV_SHELL_MAP[$_u]"
        fi
      done
      ;;
    env | sudo)
      local -a assigns=() unsets=()
      local vf=' -u -C --unset --chdir ' is_env=1 has_cmd=0
      if [[ "${w[i]##*/}" == sudo ]]; then
        vf=' -u -g -C -D -h -p -r -t -T -U '
        is_env=0
      fi
      for ((i++; i < n; i++)); do
        if [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
          assigns+=("${w[i]}")
        elif ((is_env)) && [[ "${w[i]}" == -i || "${w[i]}" == --ignore-environment ]]; then
          SEG_ENV_CLEAR=1
        elif ((is_env)) && [[ "${w[i]}" == --unset=* ]]; then
          unsets+=("${w[i]#--unset=}")
        elif ((is_env)) && [[ "${w[i]}" == -u || "${w[i]}" == --unset ]]; then
          ((i + 1 < n)) && unsets+=("${w[++i]}")
        elif [[ "$vf" == *" ${w[i]} "* ]]; then
          ((i++))
        elif [[ "${w[i]}" != -* ]]; then
          has_cmd=1
          break
        fi
      done
      if ((has_cmd)); then
        for j in ${unsets[@]+"${unsets[@]}"}; do env_unset_segment "$j"; done
      fi
      for j in ${assigns[@]+"${assigns[@]}"}; do env_assign_check "$j" segment; done
      ;;
    *) ;;
  esac
  return 0
}

_is_value_long_opt() {
  local sub="$1" opt="$2" o
  [[ "$opt" == --?* && "$opt" != *=* && ${#opt} -ge 4 ]] || return 1
  local -a opts=()
  if [[ "$sub" == "push" ]]; then
    opts=(--push-option --repo --receive-pack --exec)
  else
    opts=(--message --file --template --reuse-message --reedit-message --author --date --trailer --cleanup --fixup --squash --pathspec-from-file)
  fi
  for o in "${opts[@]}"; do
    [[ "$o" == "$opt"* ]] && return 0
  done
  return 1
}

effective_hm_env_to() {
  local -n _ehm_out="$1"
  local k
  _ehm_out=""
  for k in "${!SEG_HM_MAP[@]}"; do
    if [[ -n "${SEG_HM_MAP[$k]}" ]]; then
      _ehm_out="${SEG_HM_MAP[$k]}"
      return 0
    fi
  done
  ((SEG_ENV_CLEAR)) && return 0
  for k in "${!HM_ENV_CARRY_MAP[@]}"; do
    [[ -v "SEG_HM_MAP[$k]" ]] && continue
    if [[ -n "${HM_ENV_CARRY_MAP[$k]}" ]]; then
      _ehm_out="${HM_ENV_CARRY_MAP[$k]}"
      return 0
    fi
  done
  return 0
}

effective_skip_env_to() {
  local -n _esk_out="$1"
  if ((SEG_SKIP_SET)); then
    _esk_out="$SEG_SKIP_ENV"
  elif ((SEG_ENV_CLEAR)); then
    _esk_out=""
  else
    _esk_out="$SKIP_ENV_CARRY"
  fi
}

check_segment() {
  local -a w=("$@")
  local nseg k x ch rest sub sub_idx cv _eff_hm="" _eff_skip=""

  env_config_check "$@"
  file_write_check "$@"
  shell_c_words_to SHELL_C_WORDS "$@"
  if hook::shell_c_operand "${SHELL_C_WORDS[@]}"; then
    local INHERIT_REPOINT=$((${INHERIT_REPOINT:-0} || HOME_REPOINT || SEG_HOME_REPOINT))
    # shellcheck disable=SC2034 # false-positive: read by block-no-verify-scope.sh
    local INHERIT_TMPDIR_REPOINT=$((${INHERIT_TMPDIR_REPOINT:-0} || TMPDIR_REPOINT || SEG_TMPDIR_REPOINT))
    local -A _next_hm=()
    local _hk
    if ((! SEG_ENV_CLEAR)); then
      for _hk in "${!HM_ENV_CARRY_MAP[@]}"; do
        [[ -n "${HM_ENV_CARRY_MAP[$_hk]}" ]] && _next_hm[$_hk]="${HM_ENV_CARRY_MAP[$_hk]}"
      done
    fi
    for _hk in "${!SEG_HM_MAP[@]}"; do
      if [[ -n "${SEG_HM_MAP[$_hk]}" ]]; then
        _next_hm[$_hk]="${SEG_HM_MAP[$_hk]}"
      else
        unset "_next_hm[$_hk]"
      fi
    done
    local _next_skip="" _next_skip_exp=0
    effective_skip_env_to _next_skip
    [[ -n "$_next_skip" ]] && _next_skip_exp=1
    local -A HM_ENV_CARRY_MAP=() HM_ENV_SHELL_MAP=()
    for _hk in "${!_next_hm[@]}"; do
      HM_ENV_CARRY_MAP[$_hk]="${_next_hm[$_hk]}"
      HM_ENV_SHELL_MAP[$_hk]="${_next_hm[$_hk]}"
    done
    local SKIP_ENV_CARRY="$_next_skip" SKIP_ENV_SHELL="$_next_skip" SKIP_EXPORTED=$_next_skip_exp ALLEXPORT=0
    local BNV_OUTER_EXPANDED=${BNV_OUTER_EXPANDED:-0} _sc_idx
    # shellcheck disable=SC2154 # false-positive: set by hook::shell_c_operand in hook-shell-words.sh
    for ((_sc_idx = SHELL_C_SHIFT; _sc_idx < ${#w[@]}; _sc_idx++)); do
      if [[ "${w[_sc_idx]}" == "$HOOK_SHELL_C_OPERAND" ]] && ((${HOOK_SEG_WORD_EXPANDS[_sc_idx]:-0})); then
        BNV_OUTER_EXPANDED=1
        break
      fi
    done
    local BNV_SCRIPT="$HOOK_SHELL_C_OPERAND"
    hook::bash_parse_segments "$HOOK_SHELL_C_OPERAND" check_segment
    return 0
  fi
  if pwsh_runs_git "${SHELL_C_WORDS[@]}"; then
    SAW_GIT=1
    ((SEG_HOME_REPOINT || ${INHERIT_REPOINT:-0})) && block "config-env" \
      "BLOCKED: this PowerShell command runs git with HOME, XDG_CONFIG_HOME, GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM or GIT_TEMPLATE_DIR repointed, so git reads config or hook templates this hook never saw. $HOOK_INSTALL_FIX"
  fi

  hook::git_invocation "${w[@]}" || (($? == 3)) || return 0
  SAW_GIT=1
  ((SEG_HOME_REPOINT || ${INHERIT_REPOINT:-0})) && block "config-env" \
    "BLOCKED: this git command runs with HOME, XDG_CONFIG_HOME, GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM or GIT_TEMPLATE_DIR repointed, so git reads config or hook templates this hook never saw. $HOOK_INSTALL_FIX"
  local lc gi=$HOOK_GITINV_GI _env_in=0 _tk
  w=("${HOOK_GITINV_WORDS[@]}")
  nseg=${#w[@]}
  sub=$HOOK_GITINV_SUB
  sub_idx=$HOOK_GITINV_SUB_IDX
  for ((k = 0; k < gi; k++)); do
    _tk="${w[k]}"
    if [[ "$_tk" == *=* && "$_tk" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
      env_assign_check "$_tk" segment
    elif [[ "${_tk##*/}" == env ]]; then
      _env_in=1
    elif ((_env_in)); then
      case "$_tk" in
        -i | --ignore-environment)
          SEG_ENV_CLEAR=1
          SEG_HM_MAP=()
          SEG_SKIP_SET=1
          SEG_SKIP_ENV=""
          ;;
        -u | --unset)
          ((k + 1 < gi)) && env_unset_segment "${w[++k]}"
          ;;
        --unset=*) env_unset_segment "${_tk#--unset=}" ;;
        -u?*) env_unset_segment "${_tk#-u}" ;;
        -*) ;;
        *) _env_in=0 ;;
      esac
    fi
  done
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

  effective_hm_env_to _eff_hm
  if [[ -n "$_eff_hm" ]]; then
    block "hook-manager-env" \
      "BLOCKED: $_eff_hm disables the hook manager for this git $sub. $BYPASS_FIX"
  fi
  effective_skip_env_to _eff_skip
  if [[ -n "$_eff_skip" ]]; then
    block "hook-manager-env" \
      "BLOCKED: $_eff_skip skips hooks via SKIP for this git $sub. $BYPASS_FIX"
  fi

  ((PS_HM_ENV_DISABLED)) && block "hook-manager-env" \
    "BLOCKED: a hook-manager env var set to 0 or false (HUSKY, LEFTHOOK, ...) disables the hooks for this git $sub. $BYPASS_FIX"

  local nv_msg="BLOCKED: --no-verify / -n skips the hooks on this git $sub. $BYPASS_FIX"
  k=$((sub_idx + 1))
  while ((k < nseg)); do
    x="${w[k]}"
    if [[ "$sub" == "push" ]]; then
      case "$x" in
        -o | --push-option | --repo | --receive-pack | --exec)
          ((k += 2))
          continue
          ;;
        --push-option=* | --repo=* | --receive-pack=* | --exec=*)
          ((k++))
          continue
          ;;
        --) break ;;
        *) ;;
      esac
    else
      case "$x" in
        -m | --message | -F | --file | -t | --template | -c | -C | --author | --date | \
          --trailer | --cleanup | --fixup | --squash | --pathspec-from-file)
          ((k += 2))
          continue
          ;;
        --message=* | --file=* | --template=* | --author=* | --date=* | \
          --trailer=* | --cleanup=* | --fixup=* | --squash=* | --pathspec-from-file=*)
          ((k++))
          continue
          ;;
        --) break ;;
        *) ;;
      esac
    fi
    if _is_value_long_opt "$sub" "$x"; then
      ((k += 2))
      continue
    fi
    [[ "$x" == "--no-verify" || "$x" == "--no-verif" || "$x" == "--no-veri" ]] && block "no-verify" "$nv_msg"
    if [[ "$sub" == "commit" && "$x" =~ ^-[A-Za-z]+$ ]]; then
      rest="${x#-}"
      for ((ch = 0; ch < ${#rest}; ch++)); do
        case "${rest:ch:1}" in
          n) block "no-verify" "$nv_msg" ;;
          m | F | c | C | t | u | S | G)
            if ((ch + 1 < ${#rest})); then
              ((k++))
            else
              ((k += 2))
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
  _bnv_msg=""
  guard::too_long_to _bnv_msg "$MAX_COMMAND_LEN"
  block "too-long" "$_bnv_msg"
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
  [[ "$scan" =~ (^|[^[:alnum:]_-])(set-item|si)[[:space:]] ]] && ps_set_item_any ps_item_disables_manager "$lc"
}

ps_item_disables_manager() {
  [[ "$1" =~ ^env:[\\/]?(${HM_ALT})[_a-z0-9]*$ && "$2" =~ ^(0|false)$ ]]
}

ps_set_item_any() {
  local pred="$1" rest="$2" tok name want path val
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
    "$pred" "$path" "$val" && return 0
  done
  return 1
}

ps_is_falsy_skip_val() {
  local v="${1,,}"
  v="${v#"${v%%[![:space:]]*}"}"
  v="${v%"${v##*[![:space:]]}"}"
  case "$v" in
    '' | "''" | '""' | 0 | "'0'" | '"0"' | false | "'false'" | '"false"' | "\$false" | "\$null") return 0 ;;
    *) return 1 ;;
  esac
}

ps_item_sets_plugin_skip() {
  [[ "$1" =~ ^env:[\\/]?skip_plugin_git_hooks$ ]] && ! ps_is_falsy_skip_val "$2"
}

ps_env_sets_plugin_hook_skip() {
  local lc="${1,,}" scan head val_re rest matched_any=0
  [[ "$lc" == *skip_plugin_git_hooks* ]] || return 1
  ps::blank_herestrings "$1"
  ps::blank_quoted_spans_to scan "$PS_BLANKED"
  scan="${scan,,}"
  head='\$(\{env:|env:)skip_plugin_git_hooks\}?[[:space:]]*='
  val_re="${head}[[:space:]]*"$'([^;|&)}\r\n]*)'
  if [[ "$scan" =~ $head ]]; then
    rest="$lc"
    while [[ "$rest" =~ $val_re ]]; do
      matched_any=1
      ps_is_falsy_skip_val "${BASH_REMATCH[2]}" || return 0
      rest="${rest#*"${BASH_REMATCH[0]}"}"
    done
    ((matched_any)) || return 0
  fi
  [[ "$scan" =~ (^|[^[:alnum:]_-])(set-item|si)[[:space:]] ]] && ps_set_item_any ps_item_sets_plugin_skip "$lc" && return 0
  local sev_re=$'setenvironmentvariable\\([[:space:]]*[\'"]skip_plugin_git_hooks[\'"][[:space:]]*,[[:space:]]*([^,\\)\r\n]*)'
  if [[ "$scan" == *setenvironmentvariable* ]] && [[ "$lc" =~ $sev_re ]]; then
    ps_is_falsy_skip_val "${BASH_REMATCH[1]}" || return 0
  fi
  return 1
}

lefthook::command_skips_content "$COMMAND" && block "lefthook-content-skip" \
  "BLOCKED: this command holds a content scan's job name, tag or whole-hook skip beside LEFTHOOK_EXCLUDE or lefthook-local. $LEFTHOOK_CONTENT_SKIP_MSG"
[[ "$TOOL_NAME" == "PowerShell" && "${COMMAND,,}" =~ env:\{?lefthook_exclude\}?[[:space:]]*=[^\;\|\&]*[\$\`] ]] &&
  block "lefthook-content-skip" \
    "BLOCKED: this command sets LEFTHOOK_EXCLUDE from a value this hook cannot read, so it may drop a guardrails content scan. Spell the excluded jobs out. $LEFTHOOK_CONTENT_SKIP_MSG"

if [[ "$TOOL_NAME" == "PowerShell" ]]; then
  # shellcheck source=guard-requires.sh
  declare -F guard::require_libs >/dev/null || source "$_HOOK_SELF/guard-requires.sh"
  guard::require_libs
  # shellcheck source=block-no-verify-ps.sh
  source "$_HOOK_SELF/block-no-verify-ps.sh" || exit 70
  ps_env_disables_hook_manager "$COMMAND" && PS_HM_ENV_DISABLED=1
  ps_env_sets_plugin_hook_skip "$COMMAND" && block "plugin-hook-skip" \
    "BLOCKED: this PowerShell command sets SKIP_PLUGIN_GIT_HOOKS to bypass plugin git hooks. $BYPASS_FIX"
  ps_env_sets_hook_config "$COMMAND" && block "config-env" \
    "BLOCKED: this command hands git a hook key or another config file through GIT_CONFIG_* environment variables, or repoints HOME, XDG_CONFIG_HOME, GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM or GIT_TEMPLATE_DIR around git, so git runs hooks this hook never saw. $HOOK_INSTALL_FIX"
  ps_write_check "$COMMAND"
  guard::ps_reduce_command readonly-ok sink_allowed ps::print_unparsable_block_message
fi

hook::bash_parse_segments "$COMMAND" check_segment

env_config_pairs_check
# https://git-scm.com/docs/git-config#FILES
((HOME_REPOINT && SAW_GIT)) && block "config-env" \
  "BLOCKED: this command repoints HOME, XDG_CONFIG_HOME, GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM or GIT_TEMPLATE_DIR and runs git, so git reads config or hook templates this hook never saw. $HOOK_INSTALL_FIX"

emit_tel "ok" ""
exit 0
