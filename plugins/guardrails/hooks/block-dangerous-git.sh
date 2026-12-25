#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] || source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-dangerous-git PreToolUse open 0 2
# shellcheck source=hook-json.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-path.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-path.sh" || exit 70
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
# shellcheck source=refuse.sh
source "$_HOOK_SELF/refuse.sh" || exit 70
# shellcheck source=dangerous-git-local-source.sh
source "$_HOOK_SELF/dangerous-git-local-source.sh" || exit 70
# shellcheck source=discard-loss.sh
source "$_HOOK_SELF/discard-loss.sh" || exit 70
# shellcheck source=pinned-lease.sh
source "$_HOOK_SELF/pinned-lease.sh" || exit 70

start=${EPOCHREALTIME:-}

hook::buffer_stdin_to INPUT || {
  rc=$?
  ((rc == 2)) && exit 2
  exit 0
}

hook::require_jq_blocking "guardrails-block-dangerous-git" "block_dangerous_git_enabled"

hook::jq_fields "$INPUT" '.tool_input.command' '.cwd' '.tool_name' || exit 2

if ((HOOK_JQ_FIELDS_NUL)); then
  guard::refuse_nul
  exit 2
fi

COMMAND="${HOOK_JQ_FIELDS[0]}"
[[ -n "$COMMAND" ]] || exit 0
HOOK_REFUSE_COMMAND="$COMMAND"
HOOK_CWD="${HOOK_JQ_FIELDS[1]}"
TOOL_NAME="${HOOK_JQ_FIELDS[2]:-Bash}"

MAX_COMMAND_LEN=16384

emit_tel() { guard::emit_subject_tel block-dangerous-git "$@"; }

allowed() {
  local tok="$1" list=",${CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW:-},"
  [[ "$list" == *,"$tok",* ]]
}

RAW_BLOCKED_FORMS=" "

block() {
  local form="$1"
  allowed "$form" && return 0
  if ((${HOOK_SEG_EXTRA:-0})) && [[ "$RAW_BLOCKED_FORMS" == *" $form "* ]]; then return 0; fi
  ((${HOOK_SEG_EXTRA:-0})) || RAW_BLOCKED_FORMS+="$form "
  emit_tel "blocked" "$form"
  hook::refuse_queue "$2 $3; or the user adds $form to block_dangerous_git_allow."
}

block_discard() {
  local kind="$1" form="$2"
  allowed "$form" && return 0
  if ((${HOOK_SEG_EXTRA:-0})) && [[ "$RAW_BLOCKED_FORMS" == *" $form "* ]]; then return 0; fi
  if [[ "$TOOL_NAME" != Bash ]] || ((HOOK_ALIAS_DEPTH > 0)); then
    DISCARD_WHY=""
  elif [[ "$discard_judged" != "$kind" ]]; then
    discard_judged="$kind"
    discard::loses_nothing "$kind" "$sub" "${#seg[@]}" "${seg[@]}" ${w[@]+"${w[@]:sub_idx+1}"}
  fi
  [[ "$discard_judged" == "$kind" && -z "$DISCARD_WHY" ]] && return 0
  block "$form" "$3${DISCARD_WHY:+ ${DISCARD_WHY^}}" "$4"
}

_unpinned_lease_state=""
_unpinned_lease_source=""
unpinned_lease_blocked() {
  [[ -n "$_unpinned_lease_state" ]] && return "$_unpinned_lease_state"
  _unpinned_lease_state=1
  if [[ "${CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_UNPINNED_LEASE:-allow}" == block ]]; then
    _unpinned_lease_source="block_dangerous_git_unpinned_lease"
    _unpinned_lease_state=0
    return 0
  fi
  local choice
  guard::team_choice_to choice unpinned_lease "${HOOK_CWD:-${CLAUDE_PROJECT_DIR:-.}}" allow
  [[ "$choice" == block ]] || return 1
  _unpinned_lease_source="$_GAB_TEAM_REL"
  _unpinned_lease_state=0
}

PUSH_FORCE_FIX="--force-with-lease=<ref>:<full-sha>"

block_push_refspec_plus() {
  block "push-force" \
    "BLOCKED: a leading + on a push refspec is a force-push." \
    "Drop the +, or use $PUSH_FORCE_FIX"
}

check_push_refspec_delete() {
  ((push_operands++))
  local after_repository_operand=$((push_operands > 1))
  ((after_repository_operand)) && [[ "$1" == :?* ]] && block "push-delete" \
    "BLOCKED: the push refspec $1 has an empty source, so it deletes that ref on the remote (a lone : is the matching push and passes)." \
    "Leave the remote ref, or ask the user to delete it"
  return 0
}

block_checkout_tree_wide() {
  block_discard unstaged "checkout-dot" \
    "BLOCKED: a worktree-wide git checkout pathspec discards every unstaged change." \
    "Check out specific paths or stash first"
}

block_restore_tree_wide() {
  block_discard "$restore_kind" "restore-dot" \
    "BLOCKED: a worktree-wide git restore pathspec discards every unstaged change." \
    "Restore specific paths or stash first"
}

abbrev_match() {
  local full="$1" word="$2" min="$3" p
  [[ "$word" == --* ]] || return 1
  p="${word#--}"
  [[ -n "$p" ]] || return 1
  ((${#p} >= min)) || return 1
  [[ "$full" == "$p"* ]]
}

is_push_value_opt() {
  local x="$1"
  [[ "$x" == *=* ]] && return 1
  abbrev_match "push-option" "$x" 2 || abbrev_match "repo" "$x" 3 ||
    abbrev_match "receive-pack" "$x" 4 || abbrev_match "exec" "$x" 1
}

is_lease_opt() { abbrev_match "force-with-lease" "${1%%=*}" 7; }

_repo_oid_width=""
_repo_oid_width_key=""
_repo_oid_width_err=""
_lease_oid_width_unknown=0
repo_oid_width() {
  local key="$*" out
  [[ -n "$_repo_oid_width" && "$key" == "$_repo_oid_width_key" ]] && return 0
  _repo_oid_width_key="$key"
  _repo_oid_width=""
  _repo_oid_width_err=""
  out="$(
    exec 2>&1
    hook::git_untrusted "$@" rev-parse --show-object-format
  )" || true
  case "$out" in
    sha1) _repo_oid_width=40 ;;
    sha256) _repo_oid_width=64 ;;
    *)
      _repo_oid_width_err="${out:-could not read repository object format}"
      _repo_oid_width_key=""
      ;;
  esac
}

lease_expect_is_immutable() {
  local expect="$1"
  [[ -z "$expect" ]] && return 0
  [[ "$expect" =~ ^[0-9a-fA-F]+$ ]] || return 1
  repo_oid_width ${git_locating_opts[@]+"${git_locating_opts[@]}"}
  if [[ -z "$_repo_oid_width" ]]; then
    _lease_oid_width_unknown=1
    return 1
  fi
  ((${#expect} == _repo_oid_width))
}

git_locating_words_to() {
  local -n __glw_out="$1"
  local keep_c="$2" j=$(($3 + 1)) end="$4"
  shift 4
  local -a words=("$@")
  while ((j < end)); do
    case "${words[j]}" in
      -C | --git-dir | --work-tree | --namespace)
        ((j + 1 < end)) && { ((keep_c)) || [[ "${words[j]}" != -C ]]; } &&
          __glw_out+=("${words[j]}" "${words[j + 1]}")
        ((j += 2))
        ;;
      --git-dir=* | --work-tree=* | --namespace=*)
        __glw_out+=("${words[j]}")
        ((j++))
        ;;
      -c | --config | --config-env | --super-prefix | --attr-source | --exec-path)
        ((j += 2))
        ;;
      *) ((j++)) ;;
    esac
  done
}

collect_git_locating_opts() {
  local gi="$1" sub_idx="$2" wdir
  shift 2
  git_locating_opts=(-C "${HOOK_EFFECTIVE_BASE:-${HOOK_CWD:-${CLAUDE_PROJECT_DIR:-.}}}")
  for wdir in ${HOOK_GITINV_WRAPPER_DIRS[@]+"${HOOK_GITINV_WRAPPER_DIRS[@]}"}; do
    git_locating_opts+=(-C "$wdir")
  done
  git_locating_words_to git_locating_opts 1 "$gi" "$sub_idx" "$@"
  if ((${#HOOK_GIT_INHERITED_LOCATING_OPTS[@]})); then
    git_locating_opts+=("${HOOK_GIT_INHERITED_LOCATING_OPTS[@]}")
  fi
}

lease_refs_equivalent() {
  local left_ref="$1" right_ref="$2"
  [[ "$left_ref" == "$right_ref" ]] && return 0
  [[ "$left_ref" == refs/heads/* && "${left_ref#refs/heads/}" == "$right_ref" ]] && return 0
  [[ "$right_ref" == refs/heads/* && "${right_ref#refs/heads/}" == "$left_ref" ]] && return 0
  return 1
}

lease_ref_claimed() {
  local seen="$1" ref="$2" r
  while IFS= read -r r; do
    [[ -z "$r" ]] && continue
    lease_refs_equivalent "$r" "$ref" && return 0
  done <<<"$seen"
  return 1
}

HOOK_ALIAS_WORK_MAX=128

guard::alias_depth_max

reset_lease_state() {
  lease_tracking=0
  lease_movable=0
  lease_width_unknown=0
  lease_empty=0
  lease_unpinned=0
  _lease_oid_width_unknown=0
  lease_seen=""
}

short_has() {
  [[ "$1" =~ ^-[A-Za-z]+$ && "$1" == *"$2"* ]]
}

declare -A SHELL_ALIASES=()

alias_may_run_git() {
  local t="$1" v val
  for v in ${SHELL_ALIASES[@]+"${!SHELL_ALIASES[@]}"}; do
    [[ -n "${_mrg_seen[$v]+x}" ]] && continue
    [[ "$t" == *"$v"* ]] || continue
    _mrg_seen["$v"]=1
    val="${SHELL_ALIASES[$v]}"
    [[ "${val,,}" == *git* ]] && return 0
    alias_may_run_git "$val" && return 0
  done
  return 1
}

may_run_git() {
  local t="${1//$'\\\n'/}" v
  local -A _mrg_seen=()
  [[ "$t" == *"\$'"* ]] && return 0
  t="${t//[\\\'\"]/}"
  [[ "${t,,}" == *git* ]] && return 0
  if [[ "$t" == *'$'* && -n "$HOOK_SHELL_VARS_ON" ]]; then
    for v in ${HOOK_SHELL_VARS[@]+"${HOOK_SHELL_VARS[@]}"}; do
      [[ "${v,,}" == *git* ]] && return 0
    done
  fi
  alias_may_run_git "$t" && return 0
  return 1
}

# shellcheck disable=SC1003,SC2329 # false-positive: '\' is a literal backslash, not a quote escape; hook::_c_locale calls it by name
heredoc_body_to() {
  local -n _hb_out="$1"
  local _hb_start _hb_end _hb_quoted _hb_text
  read -r _hb_start _hb_end _hb_quoted _ <<<"$3"
  _hb_text="${2:_hb_start:_hb_end-_hb_start}"
  _hb_text="${_hb_text%$'\n'}"
  if [[ "$_hb_text" == *$'\n'* ]]; then _hb_text="${_hb_text%$'\n'*}"; else _hb_text=""; fi
  if ((! _hb_quoted)); then
    _hb_text="${_hb_text//'\\'/$'\x01'}"
    _hb_text="${_hb_text//$'\\\n'/}"
    _hb_text="${_hb_text//'\$'/'$'}"
    _hb_text="${_hb_text//'\`'/'`'}"
    _hb_text="${_hb_text//$'\x01'/'\'}"
  fi
  # shellcheck disable=SC2034 # false-positive: a nameref to the caller's variable
  _hb_out=$_hb_text
}

check_text() {
  local text="$1" want entry delim body j nth seen command_order_names_body
  local -a DOC_DELIMS=() DOC_WANTED=() DOC_BASES=() bodies=() same=()
  local DOC_ON_COMPOUND=0 LATER_LINES=0 v
  local -A ALIASES_FROM_BEFORE=()
  [[ "$text" == *$'\n'* ]] && LATER_LINES=1
  for v in ${SHELL_ALIASES[@]+"${!SHELL_ALIASES[@]}"}; do ALIASES_FROM_BEFORE["$v"]=1; done
  hook::bash_parse_segments "$text" check_parsed_segment
  ((${#DOC_WANTED[@]})) || return 0
  [[ -n "$HOOK_BPS_ZSH_AS" && "$text" == "$HOOK_BPS_ZSH_FOR" ]] && text=$HOOK_BPS_ZSH_AS
  bodies=(${HOOK_HEREDOC_BODIES[@]+"${HOOK_HEREDOC_BODIES[@]}"})
  for j in "${!DOC_WANTED[@]}"; do
    want=${DOC_WANTED[j]}
    delim=${DOC_DELIMS[want]}
    nth=0
    seen=0
    for body in "${!DOC_DELIMS[@]}"; do
      [[ "${DOC_DELIMS[body]}" == "$delim" ]] || continue
      ((body < want)) && ((++nth))
      ((++seen))
    done
    same=()
    for entry in ${bodies[@]+"${bodies[@]}"}; do
      [[ "${entry#* * * * }" == "$delim" ]] && same+=("$entry")
    done
    command_order_names_body=$((seen == ${#same[@]} && ! DOC_ON_COMPOUND))
    ((command_order_names_body)) && same=("${same[nth]}")
    for entry in ${same[@]+"${same[@]}"}; do
      hook::_c_locale heredoc_body_to body "$text" "$entry"
      may_run_git "$body" && check_lifted_text "$body" "${DOC_BASES[j]}" 1
    done
  done
}

check_lifted_text() {
  local outer_base="$HOOK_EFFECTIVE_BASE" alias_mode="${3:-0}" ak
  local -a saved_ak=() saved_av=()
  HOOK_EFFECTIVE_BASE="$2"
  if ((alias_mode)); then
    for ak in ${SHELL_ALIASES[@]+"${!SHELL_ALIASES[@]}"}; do
      saved_ak+=("$ak")
      saved_av+=("${SHELL_ALIASES[$ak]}")
    done
    ((alias_mode == 1)) && SHELL_ALIASES=()
  fi
  discard::enter "$1" "${@:4}"
  check_text "$1"
  discard::leave
  if ((alias_mode)); then
    SHELL_ALIASES=()
    for ak in "${!saved_ak[@]}"; do
      SHELL_ALIASES["${saved_ak[ak]}"]="${saved_av[ak]}"
    done
  fi
  HOOK_EFFECTIVE_BASE="$outer_base"
}

# shellcheck disable=SC2153,SC2329 # false-positive: the parse callback, which hook::bash_parse_segments sets HOOK_SEG_* for and calls by name
check_parsed_segment() {
  local seg_stdin="" seg_text="" j k name
  for j in ${HOOK_SEG_REDIR_OP[@]+"${!HOOK_SEG_REDIR_OP[@]}"}; do
    case "${HOOK_SEG_REDIR_OP[j]}" in
      '<<' | '<<-')
        DOC_DELIMS+=("${HOOK_SEG_REDIR_TARGET[j]}")
        case "$1" in
          '}' | ')' | 'fi' | 'done' | 'esac') DOC_ON_COMPOUND=1 ;;
          *) ;;
        esac
        ;;
      '<' | '<>' | '<<<') ;;
      *) continue ;;
    esac
    [[ -z "${HOOK_SEG_REDIR_FD[j]}" || "${HOOK_SEG_REDIR_FD[j]}" == 0 ]] || continue
    case "${HOOK_SEG_REDIR_OP[j]}" in
      '<<<')
        seg_stdin=text
        seg_text="${HOOK_SEG_REDIR_TARGET[j]}"
        ;;
      '<<' | '<<-') seg_stdin=$((${#DOC_DELIMS[@]} - 1)) ;;
      *) seg_stdin="" ;;
    esac
  done
  if ((${#SHELL_ALIASES[@]})); then
    k=1
    while ((k < $#)) && [[ "${!k}" == *=* ]]; do ((k++)); done
    name="${!k}"
    if [[ -n "$name" && -n "${SHELL_ALIASES[$name]+x}" ]] &&
      { ((LATER_LINES)) || [[ -n "${ALIASES_FROM_BEFORE[$name]+x}" ]]; }; then
      for j in ${HOOK_SHELL_ALIAS_SEEN[@]+"${HOOK_SHELL_ALIAS_SEEN[@]}"}; do
        [[ "$j" == "$name" ]] && name=""
      done
      local alias_text=""
      [[ -n "$name" ]] && hook::git_alias_reparse_to alias_text "!${SHELL_ALIASES[$name]}" "${@:k+1}"
      if [[ -n "$alias_text" ]] && may_run_git "$alias_text"; then
        local -a outer_seen=(${HOOK_SHELL_ALIAS_SEEN[@]+"${HOOK_SHELL_ALIAS_SEEN[@]}"})
        HOOK_SHELL_ALIAS_SEEN+=("$name")
        guard::alias_reexpand_admit shell "$alias_text" &&
          check_lifted_text "$alias_text" "$HOOK_EFFECTIVE_BASE" 0 "$@"
        HOOK_SHELL_ALIAS_SEEN=(${outer_seen[@]+"${outer_seen[@]}"})
      fi
    fi
  fi
  check_segment "$@"
}

# shellcheck disable=SC2329 # false-positive: called from check_segment, which the parse callback reaches
check_launched_text() {
  local kind="$HOOK_GIT_RESOLVED_TEXT_KIND" launched_base dir k=1 opts=1
  local -a cw=() dirs=()
  for dir in ${HOOK_GIT_RESOLVED_WRAPPER_DIRS[@]+"${HOOK_GIT_RESOLVED_WRAPPER_DIRS[@]}"}; do
    dirs+=(-C "$dir")
  done
  hook::git_effective_dir_to launched_base ${dirs[@]+"${dirs[@]}"}
  if [[ "$kind" == shell ]]; then
    may_run_git "$HOOK_GIT_RESOLVED_TEXT" &&
      check_lifted_text "$HOOK_GIT_RESOLVED_TEXT" "$launched_base" 1 "${seg[@]}"
    return 0
  fi
  if [[ "$kind" == eval ]] && may_run_git "$HOOK_GIT_RESOLVED_TEXT"; then
    HOOK_SHELL_VARS_STALE=""
    check_lifted_text "$HOOK_GIT_RESOLVED_TEXT" "$launched_base" 0 "${seg[@]}"
    # shellcheck disable=SC2034 # false-positive: read by hook::shell_vars_note
    HOOK_SHELL_VARS_STALE=1
    return 0
  fi
  ((HOOK_GIT_RESOLVED_STOP >= 0)) || return 1
  cw=("${HOOK_GIT_RESOLVED_WORDS[@]:HOOK_GIT_RESOLVED_STOP}")
  if hook::shell_c_operand "${cw[@]}"; then
    check_lifted_text "$HOOK_SHELL_C_OPERAND" "$launched_base" 1 "${seg[@]}"
    return 0
  fi
  if ((HOOK_SHELL_READS_STDIN)); then
    if [[ "$seg_stdin" == text ]]; then
      may_run_git "$seg_text" && check_lifted_text "$seg_text" "$launched_base" 1 "${seg[@]}"
    elif [[ -n "$seg_stdin" ]]; then
      DOC_WANTED+=("$seg_stdin")
      DOC_BASES+=("$launched_base")
    fi
    return 0
  fi
  case "${cw[0]}" in
    alias)
      for dir in "${cw[@]:1}"; do
        [[ "$dir" == [!=-]*=* ]] && SHELL_ALIASES["${dir%%=*}"]="${dir#*=}"
      done
      ;;
    unalias)
      for dir in "${cw[@]:1}"; do
        if ((opts)) && [[ "$dir" == -- ]]; then
          opts=0
        elif ((opts)) && [[ "$dir" == -a ]]; then
          SHELL_ALIASES=()
        elif ((! opts)) || [[ "$dir" != -* ]]; then
          [[ -n "$dir" ]] && unset 'SHELL_ALIASES[$dir]'
        fi
      done
      ;;
    trap)
      [[ "${cw[1]-}" == -- ]] && k=2
      ((k + 1 < ${#cw[@]})) && [[ "${cw[k]}" != -* ]] && may_run_git "${cw[k]}" &&
        check_lifted_text "${cw[k]}" "$launched_base" 2 "${seg[@]}"
      ;;
    *) return 1 ;;
  esac
  return 0
}

check_segment() {
  local -a w=() seg=("$@")
  local discard_judged=""
  ((${HOOK_SEG_EXTRA:-0})) || RAW_BLOCKED_FORMS=" "
  local nseg gi k x rest ch sub sub_idx staged worktree dry forced excl pos opseen
  local if_includes lease_tracking lease_movable lease_width_unknown lease_empty lease_unpinned lease_seen lease_ref lease_expect
  local -a git_locating_opts=() transfer_operands=()
  local transfer_all transfer_multiple

  local invocation_rc=0
  hook::git_invocation "$@" || invocation_rc=$?
  check_launched_text && return 0
  ((invocation_rc == 0 || invocation_rc == 3)) || return 0
  gi=$HOOK_GITINV_GI
  w=("${HOOK_GITINV_WORDS[@]}")
  nseg=${#w[@]}
  sub=$HOOK_GITINV_SUB
  sub_idx=$HOOK_GITINV_SUB_IDX
  collect_git_locating_opts "$gi" "$sub_idx" "${w[@]}"

  local exp reparse s seen_hit=0 saved_base="" saved_inherited=() composed_base
  local -a expw=() saved_seen=() nextw=()
  if [[ "$HOOK_GITINV_ALIAS_TERM" == "config-env" ]]; then
    guard::refuse_config_env_alias "$sub"
    emit_tel "blocked" "config-env-alias"
    exit 2
  fi
  for s in ${HOOK_ALIAS_SEEN[@]+"${HOOK_ALIAS_SEEN[@]}"}; do
    [[ "$s" == "$sub" ]] && {
      seen_hit=1
      break
    }
  done
  if [[ "$HOOK_GITINV_ALIAS_TERM" == "inline" ]] && ((seen_hit == 0)); then
    saved_seen=(${HOOK_ALIAS_SEEN[@]+"${HOOK_ALIAS_SEEN[@]}"})
    saved_base="${HOOK_EFFECTIVE_BASE-}"
    if ((HOOK_ALIAS_DEPTH >= HOOK_ALIAS_DEPTH_MAX)); then
      guard::refuse_alias_chain "$HOOK_ALIAS_DEPTH_MAX"
      emit_tel "blocked" "alias-depth-cap"
      exit 2
    fi
    ((++HOOK_ALIAS_DEPTH))
    HOOK_ALIAS_SEEN+=("$sub")
    for exp in ${HOOK_GITINV_ALIAS_EXPS[@]+"${HOOK_GITINV_ALIAS_EXPS[@]}"}; do
      [[ -n "$exp" ]] || continue
      if [[ "$exp" == '!'* ]]; then
        hook::git_alias_reparse_to reparse "$exp" "${w[@]:sub_idx+1}"
        HOOK_ALIAS_SEEN=()
        saved_inherited=(${HOOK_GIT_INHERITED_LOCATING_OPTS[@]+"${HOOK_GIT_INHERITED_LOCATING_OPTS[@]}"})
        HOOK_GIT_INHERITED_LOCATING_OPTS=()
        git_locating_words_to HOOK_GIT_INHERITED_LOCATING_OPTS 0 "$gi" "$sub_idx" "${w[@]}"
        hook::git_effective_dir_to composed_base ${git_locating_opts[@]+"${git_locating_opts[@]:2}"}
        HOOK_EFFECTIVE_BASE="$composed_base"
        guard::alias_reexpand_admit shell "$reparse" &&
          check_text "$reparse"
        HOOK_EFFECTIVE_BASE="$saved_base"
        HOOK_GIT_INHERITED_LOCATING_OPTS=(${saved_inherited[@]+"${saved_inherited[@]}"})
        HOOK_ALIAS_SEEN=(${saved_seen[@]+"${saved_seen[@]}"} "$sub")
      else
        hook::env_s_split "$exp"
        expw=(${HOOK_ENV_S_WORDS[@]+"${HOOK_ENV_S_WORDS[@]}"})
        nextw=("${w[@]:0:sub_idx}" ${expw[@]+"${expw[@]}"} "${w[@]:sub_idx+1}")
        guard::alias_reexpand_admit git "${nextw[@]}" && check_segment "${nextw[@]}"
      fi
    done
    ((--HOOK_ALIAS_DEPTH))
    HOOK_ALIAS_SEEN=(${saved_seen[@]+"${saved_seen[@]}"})
    HOOK_EFFECTIVE_BASE="$saved_base"
  fi

  case "$sub" in
    push)
      dry=0
      if_includes=0
      reset_lease_state
      k=$((sub_idx + 1))
      while ((k < nseg)); do
        x="${w[k]}"
        case "$x" in
          --) break ;;
          -o | --push-option | --repo | --receive-pack | --exec)
            ((k += 2))
            continue
            ;;
          -o?* | --push-option=* | --repo=* | --receive-pack=* | --exec=*) ;;
          --no-*)
            abbrev_match "dry-run" "--${x#--no-}" 2 && dry=0
            abbrev_match "force-if-includes" "--${x#--no-}" 7 && if_includes=0
            if abbrev_match "force-with-lease" "--${x#--no-}" 7; then
              reset_lease_state
            fi
            ((k++))
            continue
            ;;
          --*)
            if is_push_value_opt "$x"; then
              ((k += 2))
              continue
            fi
            ;;&
          *)
            if short_has "$x" n || abbrev_match "dry-run" "$x" 2; then
              dry=1
            fi
            abbrev_match "force-if-includes" "${x%%=*}" 7 && if_includes=1
            if is_lease_opt "$x"; then
              if [[ "$x" != *=* ]]; then
                lease_tracking=1
              else
                lease_ref="${x#*=}"
                lease_ref="${lease_ref%%:*}"
                if ! lease_ref_claimed "$lease_seen" "$lease_ref"; then
                  lease_seen="$lease_seen$lease_ref"$'\n'
                  if [[ "$x" != *=*:* ]]; then
                    lease_tracking=1
                  else
                    lease_expect="${x#*=}"
                    lease_expect="${lease_expect#*:}"
                    [[ -z "$lease_expect" ]] && lease_empty=1
                    if ! lease_expect_is_immutable "$lease_expect"; then
                      if discard::or_refuse lease::pins_a_commit "$x" "$lease_expect" "${seg[@]}"; then
                        lease_unpinned=1
                      elif ((_lease_oid_width_unknown)); then
                        lease_width_unknown=1
                      else
                        lease_movable=1
                      fi
                    fi
                  fi
                fi
              fi
            fi
            ;;
        esac
        ((k++))
      done
      ((dry)) && return 0
      if ((lease_width_unknown)); then
        block "push-lease-unsafe" \
          "BLOCKED: --force-with-lease=<ref>:<sha> needs the repo's hash format, which could not be read (${_repo_oid_width_err:-git rev-parse --show-object-format failed})." \
          "Name the repository with -C: git -C <repo> push --force-with-lease=<ref>:<full-sha>"
      fi
      if ((lease_movable)); then
        block "push-lease-unsafe" \
          "BLOCKED: --force-with-lease=<ref>:<expect> with a name (branch, tag, HEAD, short or wrong-width sha) leases against a moving target." \
          "Pass =<ref>:<full-sha>, or use --force-with-lease --force-if-includes without a value"
      fi
      if ((lease_tracking)) && ((! if_includes)); then
        block "push-lease-unsafe" \
          "BLOCKED: --force-with-lease without an expected value can still clobber work a background fetch pulled in." \
          "Use $PUSH_FORCE_FIX, resolving <full-sha> in a separate step"
      fi
      if ((lease_tracking || lease_empty || lease_unpinned)) && unpinned_lease_blocked; then
        block "push-lease-unsafe" \
          "BLOCKED: $_unpinned_lease_source allows only a lease pinned to a full commit id; this --force-with-lease pins none." \
          "Use --force-with-lease=<ref>:<full-sha>, resolving <full-sha> in a separate step"
      fi
      k=$((sub_idx + 1))
      push_operands=0
      while ((k < nseg)); do
        x="${w[k]}"
        case "$x" in
          --)
            for ((k++; k < nseg; k++)); do
              [[ "${w[k]}" == +* ]] && block_push_refspec_plus
              check_push_refspec_delete "${w[k]}"
            done
            break
            ;;
          -o | --push-option | --repo | --receive-pack | --exec)
            ((k += 2))
            continue
            ;;
          -o?* | --push-option=* | --repo=* | --receive-pack=* | --exec=*)
            ((k++))
            continue
            ;;
          --*)
            if is_push_value_opt "$x"; then
              ((k += 2))
              continue
            fi
            ;;&
          --force)
            block "push-force" \
              "BLOCKED: git push --force overwrites remote commits." \
              "Use $PUSH_FORCE_FIX"
            ;;
          --force-*) ;;
          +*)
            block_push_refspec_plus
            ;;
          -[A-Za-z]*)
            if short_has "$x" f; then
              block "push-force" \
                "BLOCKED: git push -f overwrites remote commits." \
                "Use $PUSH_FORCE_FIX"
            fi
            ;;
          *)
            if abbrev_match "mirror" "$x" 1; then
              block "push-force" \
                "BLOCKED: git push --mirror force-updates every remote ref." \
                "Push specific refs instead"
            fi
            [[ "$x" == -* ]] || check_push_refspec_delete "$x"
            ;;
        esac
        ((k++))
      done
      ;;
    reset)
      for ((k = sub_idx + 1; k < nseg; k++)); do
        x="${w[k]}"
        [[ "$x" == "--" ]] && break
        if [[ "$x" != *=* ]] && abbrev_match "pathspec-from-file" "$x" 11; then
          ((k++))
          continue
        fi
        abbrev_match "hard" "$x" 1 && block_discard all "reset-hard" \
          "BLOCKED: git reset --hard discards uncommitted work." \
          "Commit or stash first (git stash push -u), or use git reset --keep"
      done
      ;;
    clean)
      dry=0
      forced=0
      for ((k = sub_idx + 1; k < nseg; k++)); do
        x="${w[k]}"
        [[ "$x" == "--" ]] && break
        case "$x" in
          -e)
            ((k++))
            continue
            ;;
          -e?*) continue ;;
          --no-*)
            abbrev_match "dry-run" "--${x#--no-}" 1 && dry=0
            continue
            ;;
          *) ;;
        esac
        if [[ "$x" == --*=* ]] && abbrev_match "exclude" "${x%%=*}" 1; then
          continue
        fi
        if [[ "$x" != *=* ]] && abbrev_match "exclude" "$x" 1; then
          ((k++))
          continue
        fi
        if [[ "$x" =~ ^-[A-Za-z]*e[A-Za-z]*$ ]]; then
          rest="${x%%e*}"
          [[ "$x" == *e ]] && ((k++))
          [[ "$rest" == *n* ]] && dry=1
          [[ "$rest" == *f* ]] && ((++forced))
          continue
        fi
        if short_has "$x" n || abbrev_match "dry-run" "$x" 1; then
          dry=1
        fi
        if short_has "$x" f || abbrev_match "force" "$x" 1; then
          ((++forced))
        fi
      done
      ((dry)) && return 0
      ((forced)) && block_discard clean "clean-force" \
        "BLOCKED: git clean with a force flag permanently deletes untracked files." \
        "Preview with git clean -n"
      ;;
    checkout)
      excl=0
      pos=0
      opseen=0
      k=$((sub_idx + 1))
      while ((k < nseg)); do
        x="${w[k]}"
        case "$x" in
          --)
            for ((k++; k < nseg; k++)); do
              is_tree_wide_pathspec "${w[k]}" && block_checkout_tree_wide
              if is_exclude_pathspec "${w[k]}"; then ((excl++)); else ((pos++)); fi
            done
            break
            ;;
          --pathspec-*)
            rest="${x%%=*}"
            if abbrev_match "pathspec-from-file" "$rest" 11; then
              block_discard unstaged "checkout-dot" \
                "BLOCKED: git checkout --pathspec-from-file can address the whole worktree, and the file cannot be checked." \
                "Pass explicit paths instead"
              if [[ "$x" == *=* ]]; then ((k++)); else ((k += 2)); fi
            else
              ((k++))
            fi
            continue
            ;;
          -b | -B | --orphan | --conflict)
            ((k += 2))
            continue
            ;;
          -b?* | -B?*)
            ((k++))
            continue
            ;;
          *)
            if [[ "$x" != *=* ]] &&
              { abbrev_match "conflict" "$x" 1 || abbrev_match "orphan" "$x" 2; }; then
              ((k += 2))
              continue
            fi
            if short_has "$x" f || abbrev_match "force" "$x" 1; then
              block_discard all "checkout-force" \
                "BLOCKED: git checkout -f/--force throws away local modifications." \
                "Commit or stash first"
            fi
            is_tree_wide_pathspec "$x" && block_checkout_tree_wide
            if [[ "$x" != -* ]]; then
              if is_exclude_pathspec "$x"; then
                ((excl++))
              elif ((opseen)) || [[ "$x" == :* ]]; then
                ((pos++))
              fi
              opseen=1
            fi
            ;;
        esac
        ((k++))
      done
      ((excl > 0 && pos == 0)) && block_discard unstaged "checkout-dot" \
        "BLOCKED: an exclude-only git checkout pathspec restores everything outside the excluded set." \
        "Add positive paths to scope the checkout"
      ;;
    switch)
      k=$((sub_idx + 1))
      while ((k < nseg)); do
        x="${w[k]}"
        case "$x" in
          --) break ;;
          -c | -C | --create | --force-create | --orphan | --conflict)
            ((k += 2))
            continue
            ;;
          -c?* | -C?*)
            ((k++))
            continue
            ;;
          *)
            if [[ "$x" != *=* ]] &&
              { abbrev_match "conflict" "$x" 2 || abbrev_match "create" "$x" 2 ||
                abbrev_match "force-create" "$x" 7 || abbrev_match "orphan" "$x" 2; }; then
              ((k += 2))
              continue
            fi
            if short_has "$x" f || abbrev_match "force" "$x" 1 ||
              abbrev_match "discard-changes" "$x" 2; then
              block_discard all "checkout-force" \
                "BLOCKED: git switch -f/--discard-changes throws away local modifications." \
                "Commit or stash first"
            fi
            ;;
        esac
        ((k++))
      done
      ;;
    restore)
      staged=0
      worktree=0
      for ((k = sub_idx + 1; k < nseg; k++)); do
        x="${w[k]}"
        [[ "$x" == "--" ]] && break
        case "$x" in
          --no-*)
            rest="--${x#--no-}"
            abbrev_match "staged" "$rest" 2 && staged=0
            abbrev_match "worktree" "$rest" 1 && worktree=0
            ;;
          --s* | --w*)
            abbrev_match "staged" "$x" 2 && staged=1
            abbrev_match "worktree" "$x" 1 && worktree=1
            ;;
          -[A-Za-z]*)
            if [[ "$x" =~ ^-[A-Za-z]+$ ]]; then
              rest="${x#-}"
              for ((ch = 0; ch < ${#rest}; ch++)); do
                case "${rest:ch:1}" in
                  S) staged=1 ;;
                  W) worktree=1 ;;
                  *) ;;
                esac
              done
            fi
            ;;
          *) ;;
        esac
      done
      if ((staged == 0 || worktree == 1)); then
        local restore_kind=unstaged
        ((staged)) && restore_kind=all
        excl=0
        pos=0
        k=$((sub_idx + 1))
        while ((k < nseg)); do
          x="${w[k]}"
          case "$x" in
            --)
              for ((k++; k < nseg; k++)); do
                is_tree_wide_pathspec "${w[k]}" && block_restore_tree_wide
                if is_exclude_pathspec "${w[k]}"; then ((excl++)); else ((pos++)); fi
              done
              break
              ;;
            --pathspec-*)
              rest="${x%%=*}"
              if abbrev_match "pathspec-from-file" "$rest" 11; then
                block_discard "$restore_kind" "restore-dot" \
                  "BLOCKED: git restore --pathspec-from-file can address the whole worktree, and the file cannot be checked." \
                  "Pass explicit paths instead"
                if [[ "$x" == *=* ]]; then ((k++)); else ((k += 2)); fi
              else
                ((k++))
              fi
              continue
              ;;
            -s | --source | --conflict)
              ((k += 2))
              continue
              ;;
            *)
              if [[ "$x" != *=* ]] &&
                { abbrev_match "source" "$x" 2 || abbrev_match "conflict" "$x" 1; }; then
                ((k += 2))
                continue
              fi
              is_tree_wide_pathspec "$x" && block_restore_tree_wide
              if [[ "$x" != -* ]]; then
                if is_exclude_pathspec "$x"; then ((excl++)); else ((pos++)); fi
              fi
              ;;
          esac
          ((k++))
        done
        ((excl > 0 && pos == 0)) && block_discard "$restore_kind" "restore-dot" \
          "BLOCKED: an exclude-only git restore pathspec discards everything outside the excluded set." \
          "Add positive paths to scope the restore"
      fi
      ;;
    clone)
      transfer_operands_scan clone
      ((${#transfer_operands[@]})) && check_transfer_source "${transfer_operands[0]}"
      ;;
    fetch | pull)
      transfer_operands_scan "$sub"
      check_fetch_sources
      ;;
    *) ;;
  esac

  return 0
}

if ((${#COMMAND} > MAX_COMMAND_LEN)); then
  _bdg_msg=""
  guard::too_long_to _bdg_msg "$MAX_COMMAND_LEN"
  printf '%s\n' "$_bdg_msg" >&2
  emit_tel "blocked" "too-long"
  exit 2
fi

if [[ "$TOOL_NAME" == "PowerShell" ]]; then
  # shellcheck source=guard-requires.sh
  declare -F guard::require_libs >/dev/null || source "$_HOOK_SELF/guard-requires.sh"
  guard::require_libs
  guard::ps_reduce_command interrogation-ok allowed ps::print_unparsable_git_block_message
fi

HOOK_ALIAS_SEEN=()
HOOK_ALIAS_DEPTH=0
HOOK_SHELL_C_OPERAND=""
HOOK_SHELL_READS_STDIN=0
HOOK_SHELL_VARS=()
HOOK_HEREDOC_BODIES=()
HOOK_SEG_REDIR_OP=()
HOOK_SEG_REDIR_TARGET=()
HOOK_GIT_RESOLVED_TEXT_KIND=""
HOOK_GIT_RESOLVED_TEXT=""
HOOK_GIT_RESOLVED_STOP=-1
HOOK_GIT_RESOLVED_WORDS=()
HOOK_GIT_RESOLVED_WRAPPER_DIRS=()
HOOK_SHELL_ALIAS_SEEN=()

HOOK_EFFECTIVE_BASE="${HOOK_CWD:-${CLAUDE_PROJECT_DIR:-.}}"
HOOK_GIT_INHERITED_LOCATING_OPTS=()

discard::enter "$COMMAND"
check_text "$COMMAND"

hook::refuse_flush
emit_tel "ok" ""
exit 0
