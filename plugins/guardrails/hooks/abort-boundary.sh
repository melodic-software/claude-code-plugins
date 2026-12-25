# shellcheck shell=bash

[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] && return 0
readonly _GUARDRAILS_ABORT_BOUNDARY_LOADED=1

_GUARD_LIB_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_GUARD_LIB_DIR" == "${BASH_SOURCE[0]}" ]] && _GUARD_LIB_DIR=.
# shellcheck source=unread-command.sh
source "$_GUARD_LIB_DIR/unread-command.sh"

_GAB_NAME=""
_GAB_EVENT=""
_GAB_POSTURE="open"
_GAB_CHOSEN=" "

_GUARD_SAID=" "
guard::say_once() {
  [[ "$_GUARD_SAID" == *" $1 "* ]] && return 0
  _GUARD_SAID+="$1 "
  printf '%s\n' "$2" >&2
}

guard::refuse_nul() {
  guard::say_once nul "BLOCKED: the payload carries a NUL byte. Reissue the call without it."
}
guard::refuse_unparsable() {
  guard::say_once unparsable "BLOCKED: the hook payload could not be parsed."
}

guard::too_long_to() {
  local limit="$2"
  printf -v "$1" 'BLOCKED: command over %s chars is too long to check. Write file content with the Write tool, or split the command into shorter ones.' "$limit"
}

_GUARD_PS_TEXT=""
_GUARD_PS_CB=""
_GUARD_PS_IN_CB=0
_GUARD_BPS_REFUSE_DEF=""

guard::ps_parse_segments() {
  local rc=0
  if [[ -z "$_GUARD_BPS_REFUSE_DEF" ]]; then
    _GUARD_BPS_REFUSE_DEF=$(declare -f hook::_bps_refuse)
    eval "${_GUARD_BPS_REFUSE_DEF/hook::_bps_refuse/guard::_bps_refuse_base}"
  fi
  _GUARD_PS_TEXT=$2
  _GUARD_PS_CB=$3
  _GUARD_PS_IN_CB=0
  # shellcheck disable=SC2329 # false-positive: hook::bash_parse_segments calls it by name
  hook::_bps_refuse() { guard::_ps_refuse; }
  hook::bash_parse_segments "$1" guard::_ps_segment || rc=$?
  eval "$_GUARD_BPS_REFUSE_DEF"
  return "$rc"
}

guard::_ps_segment() {
  local rc=0
  _GUARD_PS_IN_CB=1
  "$_GUARD_PS_CB" "$@" || rc=$?
  _GUARD_PS_IN_CB=0
  return "$rc"
}

guard::_ps_refuse() {
  ((_GUARD_PS_IN_CB || ${HOOK_BPS_FAIL_OPEN:-0})) && guard::_bps_refuse_base
  local why="${HOOK_BPS_FAIL-}" what="" advice="" arr=0 text="" rest pre q
  local splat_re='(^|[[:space:]])@[A-Za-z_]' gh_re='(^|[^[:alnum:]_.-])gh(\.exe)?([^[:alnum:]_.-]|$)'
  local pos_re='^(shfmt rejects it as bash: )(<standard input>:)?[0-9]+:[0-9]+: (.*)$'
  case "$why" in
    'shfmt rejects it as bash'* | 'an extglob pattern'*) ;;
    *) guard::_bps_refuse_base ;;
  esac
  if [[ -n "${__hu_bspan:-}${HOOK_BPS_SPAN:-}" || "${__hu_bcmd-}" != "$_GUARD_PS_TEXT" ]] && [[ "$why" =~ $pos_re ]]; then
    why="${BASH_REMATCH[1]}${BASH_REMATCH[3]}; its line:col counts in a copy the guard rewrote, so it is left out"
  fi
  rest=$_GUARD_PS_TEXT
  while [[ "$rest" == *[\'\"]* ]]; do
    pre=${rest%%[\'\"]*}
    q=${rest:${#pre}:1}
    rest=${rest:${#pre}+1}
    text+="$pre "
    if [[ "$rest" == *"$q"* ]]; then rest=${rest#*"$q"}; else rest=""; fi
  done
  text+=$rest
  if [[ "$text" == *'@('* ]]; then
    what+=', an `@(...)` array'
    arr=1
  fi
  if [[ "$text" =~ $splat_re ]]; then
    what+=', a splatted argument list (`& gh @var`)'
    arr=1
  fi
  [[ -z "$what" && "$text" == *'('* ]] && what=', `(...)` grouping or a method call'
  [[ -n "$what" ]] || what=', syntax bash does not share'
  if ((arr)); then
    advice=' Run gh posts and merges from the Bash tool with literal arguments, not a splatted or loop-built array.'
  elif [[ "$text" =~ $gh_re ]]; then
    advice=' Run gh posts and merges from the Bash tool with literal arguments.'
  fi
  guard::pass_unread "$why" "${__hu_bcmd-}"
  guard::say_once ps-unparsable "BLOCKED: the guard reads PowerShell through a bash parser and got no parse ($why), so it cannot check this call. PowerShell construct: ${what#, }.$advice"
  exit 2
}

# shellcheck disable=SC2154 # false-positive: HOOK_JQ_FIELDS_NUL is hook::jq_fields', loaded by every caller
guard::payload_verdict() {
  if (($1 == 2)); then
    guard::refuse_unparsable
    return 2
  fi
  (($1 == 0)) || return 3
  if ((HOOK_JQ_FIELDS_NUL)); then
    guard::refuse_nul
    return 2
  fi
  return 0
}
guard::refuse_alias_chain() {
  guard::say_once alias-chain "BLOCKED: checking this git alias chain needs over $1 re-expansions. Run the subcommand directly."
}
guard::emit_subject_tel() {
  [[ -n "${start-}" ]] || return 0
  hook::telemetry_enabled || return 0
  local subject data tool="${TOOL_NAME-}"
  hook::extract_bash_subject_to subject "$tool" "${COMMAND-}"
  hook::json_str_object_to data tool "$tool" subject "$subject" form "$3"
  hook::emit_telemetry "$1" "PreToolUse" "$2" "$start" "$data" "${CLAUDE_PROJECT_DIR:-}"
}
guard::emit_form_tel() {
  [[ -n "${start-}" ]] || return 0
  hook::telemetry_enabled || return 0
  local data
  hook::json_str_object_to data tool "${TOOL_NAME-}" form "$3"
  hook::emit_telemetry "$1" "PreToolUse" "$2" "$start" "$data" "${CLAUDE_PROJECT_DIR:-}"
}
# shellcheck disable=SC2154 # false-positive: HOOK_ALIAS_WORK_MAX is hook-git-parse.sh's, loaded by every caller
guard::alias_reexpand_admit() {
  hook::git_alias_admit "$@"
  local rc=$?
  ((rc == 2)) || return "$rc"
  guard::refuse_alias_chain "$HOOK_ALIAS_WORK_MAX"
  emit_tel "blocked" "alias-traversal-cap"
  exit 2
}
guard::alias_depth_max() {
  local file line cap
  HOOK_ALIAS_DEPTH_MAX=
  for file in /proc/self/limits ${GUARDRAILS_PROC_LIMITS:+"$GUARDRAILS_PROC_LIMITS"}; do
    cap=25
    if [[ -r "$file" ]]; then
      while IFS= read -r line; do
        if [[ "$line" =~ ^Max\ stack\ size[[:space:]]+([0-9]+)[[:space:]] ]]; then
          cap=$((10#${BASH_REMATCH[1]} / 1024 / 20))
          break
        fi
      done <"$file"
    fi
    ((cap <= 409)) || cap=409
    [[ -n "$HOOK_ALIAS_DEPTH_MAX" ]] && ((cap >= HOOK_ALIAS_DEPTH_MAX)) || HOOK_ALIAS_DEPTH_MAX=$cap
  done
  if [[ "${GUARDRAILS_ALIAS_DEPTH_MAX-}" =~ ^[0-9]+$ ]] && ((10#$GUARDRAILS_ALIAS_DEPTH_MAX < HOOK_ALIAS_DEPTH_MAX)); then
    HOOK_ALIAS_DEPTH_MAX=$((10#$GUARDRAILS_ALIAS_DEPTH_MAX))
  fi
}
guard::refuse_config_env_alias() {
  guard::say_once "config-env-$1" "BLOCKED: git alias '$1' is defined via --config-env, so its expansion cannot be checked. Define it in git config or run the subcommand directly."
}

# shellcheck disable=SC2154 # false-positive: HOOK_NOTICE_TO_USER is set by hook::notice_once
guard::bad_switch_notice() {
  hook::notice_once "guardrails-bad-switch-$1" "$3" || return 0
  [[ "$HOOK_NOTICE_TO_USER" == 1 ]] || return 0
  hook::emit_channels PreToolUse "" "guardrails: $1=$2 is not true or false, so the guard stays on. Fix it in /plugin configure."
}

guard::abort_boundary() {
  # shellcheck disable=SC2034 # false-positive: read by guard::pass_unread
  GUARD_UNREAD_CHECK=""
  # shellcheck disable=SC2034 # false-positive: read by hook::refuse_flush
  HOOK_REFUSE_PENDING=()
  _GAB_NAME="$1"
  _GAB_EVENT="$2"
  case "$3" in
    open | closed) _GAB_POSTURE="$3" ;;
    *)
      printf 'guardrails %s: abort boundary posture %q is not open or closed; using open\n' "$1" "$3" >&2
      _GAB_POSTURE="open"
      ;;
  esac
  shift 3
  _GAB_CHOSEN=" $* "
  trap guard::_abort_on_exit EXIT
}

guard::abort_boundary_release() {
  trap - EXIT
}

guard::_abort_json_escape_to() {
  local __gab_s="$2"
  __gab_s="${__gab_s//\\/\\\\}"
  __gab_s="${__gab_s//\"/\\\"}"
  __gab_s="${__gab_s//$'\n'/\\n}"
  __gab_s="${__gab_s//$'\r'/\\r}"
  __gab_s="${__gab_s//$'\t'/\\t}"
  printf -v "$1" '%s' "$__gab_s"
}

_GAB_CONTINUE=""

guard::_abort_on_exit() {
  local rc=$?
  trap - EXIT
  if [[ -n "$_GAB_CONTINUE" ]]; then
    "$_GAB_CONTINUE" "$rc"
  fi
  guard::_abort_settle "$rc" && return 0
  [[ -n "$_GAB_DOC" ]] && printf '%s\n' "$_GAB_DOC"
  exit "$_GAB_RC"
}

readonly _GAB_GUARDS=" block-body-format-violation block-cd-prefix block-convention-violation block-credential-read block-cross-domain block-dangerous-git block-exported-msys-pathconv block-fix-request-post block-foreground-wait block-github-post-content block-lane-pr-disable-auto block-lefthook-content-skip block-main-checkout-edit block-no-verify block-noncanonical-commit block-pr-poller block-remote-exec block-root-delete-target block-semicolon-chain block-windows-drive-tmp hardcoded-path-check merge-guard run-guards secret-pattern-detection settings-write-ask warn-plugin-cache-walk "
_GAB_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_GAB_DIR" == "${BASH_SOURCE[0]}" ]] && _GAB_DIR=.
_GAB_TEAM_CANDIDATES=("config/guardrails.yaml" "docs/conventions/guardrails.yaml")
_GAB_TEAM_REL="docs/conventions/guardrails.yaml"
_GAB_DENY_RESOLVED=0
_GAB_DENY_OPT=" "
_GAB_DENY_TEAM=" "
_GAB_DENY_UNKNOWN=" "
_GAB_DENY_NOTE=""

guard::team_choice_to() {
  local __gtc_root __gtc_text __gtc_recs __gtc_val __gtc_cand __gtc_key=$'\n'"$2"$'\t' __gtc_have=0
  printf -v "$1" '%s' "$4"
  hook::repo_root_to __gtc_root "$3" || return 0
  for __gtc_cand in "${_GAB_TEAM_CANDIDATES[@]}"; do
    __gtc_text=$(hook::git_untrusted -C "$__gtc_root" show "refs/remotes/origin/HEAD:$__gtc_cand" 2>/dev/null) || continue
    if ! __gtc_recs=$(LC_ALL=C awk -v STRICT=1 -f "$_GAB_DIR/yaml-subset.awk" <<<"$__gtc_text" 2>/dev/null); then
      printf 'guardrails: %s does not parse; %s stays %s.\n' "$__gtc_cand" "$2" "$4" >&2
      continue
    fi
    __gtc_recs=$'\n'"$__gtc_recs"
    [[ "$__gtc_recs" == *"$__gtc_key"* ]] || continue
    __gtc_val="${__gtc_recs#*"$__gtc_key"}"
    __gtc_val="${__gtc_val%%$'\n'*}"
    case "$__gtc_val" in
      block)
        _GAB_TEAM_REL="$__gtc_cand"
        printf -v "$1" '%s' "block"
        return 0
        ;;
      allow)
        if ((! __gtc_have)); then
          _GAB_TEAM_REL="$__gtc_cand"
          printf -v "$1" '%s' "allow"
          __gtc_have=1
        fi
        ;;
      *) printf "guardrails: %s sets %s: '%s', not allow or block; it stays %s.\n" "$__gtc_cand" "$2" "$__gtc_val" "$4" >&2 ;;
    esac
  done
}

guard::_abort_deny_add() {
  local list="$1," item
  while [[ -n "$list" ]]; do
    item="${list%%,*}"
    list="${list#*,}"
    item="${item#"${item%%[![:space:]]*}"}"
    item="${item%"${item##*[![:space:]]}"}"
    [[ -n "$item" ]] || continue
    if [[ "$_GAB_GUARDS" == *" $item "* ]]; then
      printf -v "$2" '%s%s ' "${!2}" "$item"
      continue
    fi
    item="${item//[^[:print:]]/?}"
    if [[ "$_GAB_DENY_UNKNOWN" != *" $item "* ]]; then
      _GAB_DENY_UNKNOWN+="$item "
    fi
  done
}

guard::_abort_deny_resolve() {
  ((_GAB_DENY_RESOLVED)) && return 0
  _GAB_DENY_RESOLVED=1
  guard::_abort_deny_add "${CLAUDE_PLUGIN_OPTION_DENY_ON_CRASH-}" _GAB_DENY_OPT
  local text="" recs k v cand before_len matched_rels=""
  for cand in "${_GAB_TEAM_CANDIDATES[@]}"; do
    text=$(command git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null -C "${CLAUDE_PROJECT_DIR:-.}" show "refs/remotes/origin/HEAD:$cand" 2>/dev/null) || continue
    if recs=$(LC_ALL=C command awk -f "$_GAB_DIR/yaml-subset.awk" <<<"$text" 2>/dev/null); then
      before_len="${#_GAB_DENY_TEAM}"
      while IFS=$'\t' read -r k v; do
        [[ "$k" == deny_on_crash || "$k" =~ ^deny_on_crash\.[0-9]+$ ]] &&
          guard::_abort_deny_add "$v" _GAB_DENY_TEAM
      done <<<"$recs"
      if ((${#_GAB_DENY_TEAM} > before_len)); then
        matched_rels="${matched_rels:+${matched_rels} and }$cand"
      fi
    else
      _GAB_DENY_NOTE+=" $cand does not parse, so its deny_on_crash was not read."
    fi
  done
  [[ -n "$matched_rels" ]] && _GAB_TEAM_REL="$matched_rels"
  [[ "$_GAB_DENY_UNKNOWN" == " " ]] ||
    _GAB_DENY_NOTE+=" deny_on_crash names no guard that gates a tool call:${_GAB_DENY_UNKNOWN% }; ignored."
}

_GAB_DOC=""
_GAB_RC=0
guard::_abort_settle() {
  local rc="$1"
  _GAB_DOC=""
  _GAB_RC=0
  [[ "$_GAB_CHOSEN" == *" $rc "* ]] && return 0
  local msg="" note=""
  if [[ "$_GAB_POSTURE" != closed ]]; then
    guard::_abort_deny_resolve
    note="$_GAB_DENY_NOTE"
    _GAB_DENY_NOTE=""
    local why="" how=""
    if [[ "$_GAB_DENY_OPT" == *" $_GAB_NAME "* ]]; then
      why="the deny_on_crash option names this guard"
      how="from deny_on_crash in /plugin configure"
    fi
    if [[ "$_GAB_DENY_TEAM" == *" $_GAB_NAME "* ]]; then
      if [[ -n "$why" ]]; then
        why="the deny_on_crash option and deny_on_crash in ${_GAB_TEAM_REL} both name this guard"
        how+=" and from deny_on_crash in ${_GAB_TEAM_REL} on the default branch"
      else
        why="deny_on_crash in ${_GAB_TEAM_REL} names this guard"
        how="from that list on the default branch"
      fi
    fi
    if [[ -n "$why" ]]; then
      msg="guardrails ${_GAB_NAME}: guard did not run (internal error, rc=${rc}); deny-on-crash: this tool call is denied because ${why}. To let such a call through with a notice instead, remove ${_GAB_NAME} ${how}. The failing line is on the hook's stderr.${note}"
      printf '%s\n' "$msg" >&2
      _GAB_RC=2
      return 1
    fi
  fi
  if [[ "$_GAB_POSTURE" == closed ]]; then
    msg="guardrails ${_GAB_NAME}: guard did not run (internal error, rc=${rc}); fail-closed: this tool call is denied because the guard could not check it. The failing line is on the hook's stderr."
    printf '%s\n' "$msg" >&2
    _GAB_RC=2
    return 1
  fi
  msg="guardrails ${_GAB_NAME}: guard did not run (internal error, rc=${rc}); this call was not checked. Details: claude --debug.${note}"
  printf '%s\n' "$msg" >&2
  local esc
  guard::_abort_json_escape_to esc "$msg"
  _GAB_DOC='{"systemMessage":"'"$esc"'"}'
  return 1
}
