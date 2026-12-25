#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_SEMICOLON_CHAIN_ENABLED:-false}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] || source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-semicolon-chain PreToolUse open 0 2
# shellcheck source=hook-json.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-stdin.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-output.sh" || exit 70
# shellcheck source=hook-telemetry.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-telemetry.sh" || exit 70
# shellcheck source=command-lex.sh
source "$_HOOK_SELF/command-lex.sh" || exit 70

start=${EPOCHREALTIME:-}

hook::buffer_stdin_to INPUT || {
  rc=$?
  ((rc == 2)) && exit 2
  exit 0
}

hook::require_jq_blocking "guardrails-block-semicolon-chain" "block_semicolon_chain_enabled"

jq_rc=0
hook::jq_fields "$INPUT" '.tool_input.command' '.tool_name' || jq_rc=$?
guard::payload_verdict "$jq_rc" || exit $(($? == 3 ? 0 : 2))

COMMAND="${HOOK_JQ_FIELDS[0]}"
TOOL_NAME="${HOOK_JQ_FIELDS[1]:-Bash}"
[[ -n "$COMMAND" ]] || exit 0

MAX_COMMAND_LEN=16384
((${#COMMAND} > MAX_COMMAND_LEN)) && exit 0

[[ "$COMMAND" == *';'* ]] || exit 0
_bsc_low="${COMMAND,,}"
[[ "$_bsc_low" == *git* || "$_bsc_low" == *gh* ]] || exit 0

bsc::emit_tel() { guard::emit_form_tel block-semicolon-chain "$@"; }

bsc::block() {
  local target="$1" fix
  if [[ "$TOOL_NAME" == PowerShell ]]; then
    fix="Use \`&&\` (PowerShell 7+) or \`; if (\$?) { ... }\` (Windows PowerShell 5.1) instead of bare \`;\` so \`$target\` only runs when the preceding step succeeds."
  else
    fix="Use \`&&\` instead of \`;\` so \`$target\` only runs when the preceding step succeeds."
  fi
  printf '%s\n' \
    "BLOCKED: unconditional semicolon (;) before \`$target\`. If the preceding command fails (build, lint, test, amend, or cd), \`$target\` still runs." \
    "$fix" >&2
  bsc::emit_tel blocked "$target"
  exit 2
}

bsc::is_ps_pure_assign() {
  [[ "$TOOL_NAME" == PowerShell ]] || return 1
  local rhs="" rhs_q=0 rest="$*"
  [[ "$rest" != *'$('* && "$rest" != *'`'* ]] || return 1
  if (($# == 1)) && [[ "$1" =~ ^\$[A-Za-z_][A-Za-z0-9_:]*=(.*)$ ]]; then
    rhs="${BASH_REMATCH[1]}"
    rhs_q="${cur_q[0]:-0}"
  elif (($# == 3)) && [[ "$1" =~ ^\$[A-Za-z_][A-Za-z0-9_:]*$ && "$2" == '=' ]]; then
    rhs="$3"
    rhs_q="${cur_q[2]:-0}"
  else
    return 1
  fi
  ((rhs_q)) && return 0
  [[ "${rhs,,}" =~ ^(-?[0-9]+(\.[0-9]+)?|\$[a-z_][a-z0-9_:]*|\$true|\$false|\$null)$ ]]
}

bsc::is_control_lead() {
  case "$1" in
    do | then | else | elif | fi | done | 'esac' | '}') return 0 ;;
    *) return 1 ;;
  esac
}

bsc::is_control_opener() {
  case "$1" in
    do | then | else | elif) return 0 ;;
    *) return 1 ;;
  esac
}

bsc::unwrap_cmd() {
  guard::lex_unwrap_to _bsc_out guard::lex_basename_to '[&!{]' "$@"
}

bsc::next_operand() {
  sub=""
  while ((i < n)); do
    case "$1:${_bsc_out[i]}" in
      git:-C | git:-c | git:--git-dir | git:--work-tree | git:--namespace | git:--super-prefix | git:--config-env | \
        git:--attr-source | gh:-R | gh:--repo | gh:--hostname)
        ((i += 2))
        ;;
      "$1:"-*)
        ((i++))
        ;;
      *)
        sub="${_bsc_out[i],,}"
        return 0
        ;;
    esac
  done
}

bsc::target_of() {
  _bsc_target=""
  local -a _bsc_out=()
  bsc::unwrap_cmd "$@"
  ((${#_bsc_out[@]} >= 2)) || return 1
  local cmd=""
  guard::lex_basename_to cmd "${_bsc_out[0]}"
  local i=1 n=${#_bsc_out[@]} sub=""
  if [[ "$cmd" == git ]]; then
    bsc::next_operand git
    case "$sub" in
      commit | push)
        _bsc_target="git $sub"
        return 0
        ;;
      *) return 1 ;;
    esac
  elif [[ "$cmd" == gh ]]; then
    bsc::next_operand gh
    if [[ "$sub" == pr ]]; then
      ((i++))
      bsc::next_operand gh
      case "$sub" in
        create | merge | edit | close | reopen | ready | comment | review | update-branch | lock | unlock)
          _bsc_target="gh pr $sub"
          return 0
          ;;
        *) return 1 ;;
      esac
    fi
  fi
  return 1
}

bsc::is_passthrough_cmd() {
  bsc::is_control_lead "$1" && return 1
  local -a _bsc_out=()
  bsc::unwrap_cmd "$@"
  ((${#_bsc_out[@]} > 0)) || return 1
  local cmd=""
  guard::lex_basename_to cmd "${_bsc_out[0]}"
  case "$cmd" in
    cd | pushd | popd | echo | printf | cat | set-location | sl | write-output)
      return 0
      ;;
    git)
      local i=1 n=${#_bsc_out[@]} sub=""
      bsc::next_operand git
      case "$sub" in
        add | stage) return 0 ;;
        *) return 1 ;;
      esac
      ;;
    *) return 1 ;;
  esac
}

bsc::_expansions_are_plain() {
  local word="$1"
  [[ "$word" != *'`'* ]] || return 1
  while [[ "$word" == *'$'* ]]; do
    word="${word#*'$'}"
    [[ "$word" =~ ^([A-Za-z_]|\{[A-Za-z_][A-Za-z0-9_]*\}|[0-9?#!@*]) ]] || return 1
  done
}

bsc::is_harmless_assign() {
  local w name
  for w in "$@"; do
    [[ "$w" =~ ^([A-Za-z_][A-Za-z0-9_]*)= && "$w" != *['$`']* ]] || return 1
    name="${BASH_REMATCH[1]}"
    case "$name" in
      PATH | HOME | IFS | ENV | BASH_ENV | GIT_* | GH_* | GITHUB_* | SSH_* | LD_* | XDG_* | DYLD_*) return 1 ;;
      *) ;;
    esac
  done
}

_bsc_re_dup_token='^[0-9]*>&[0-9]+$'

bsc::is_harmless_printf() {
  local re_assigns_variable='%[^A-Za-z%]*[hlLjzt]*n'
  while (($#)) && [[ "$1" =~ $_bsc_re_dup_token ]]; do shift; done
  [[ "${1:-}" != -- ]] || shift
  while (($#)) && [[ "$1" =~ $_bsc_re_dup_token ]]; do shift; done
  local format="${1:-}"
  [[ "$format" != -* && "$format" != *['$*?[{']* && ! "${format//%%/}" =~ $re_assigns_variable ]]
}

bsc::is_harmless_date() {
  while (($#)); do
    [[ "$1" != *['$*?[{']* ]] || return 1
    case "$1" in
      -d | -r | --date | --reference)
        [[ "${2:-}" != *['$*?[{']* ]] || return 1
        shift
        ;;
      +* | -u | -R | -I* | --utc | --universal | --rfc-* | --iso-8601* | --date=* | --reference=*) ;;
      *) [[ "$1" =~ $_bsc_re_dup_token ]] || return 1 ;;
    esac
    (($# == 0)) || shift
  done
}

bsc::is_harmless_git() {
  local w
  for w in "$@"; do
    [[ "$w" != *['$*?[{']* ]] || return 1
    case "$w" in
      --ou* | --ch* | --ex* | --qui*) return 1 ;;
      *) ;;
    esac
  done
  while [[ "${1:-}" == -C && $# -gt 2 ]]; do shift 2; done
  case "${1:-}" in
    status | log | show) return 0 ;;
    *) return 1 ;;
  esac
}

bsc::is_harmless_cmd() {
  local w
  bsc::is_harmless_assign "$@" && return 0
  for w in "$@"; do
    bsc::_expansions_are_plain "$w" || return 1
  done
  case "$1" in
    echo | true | : | pwd | ls | cat | head | tail | wc) return 0 ;;
    printf) bsc::is_harmless_printf "${@:2}" ;;
    date) bsc::is_harmless_date "${@:2}" ;;
    git) bsc::is_harmless_git "${@:2}" ;;
    gh) [[ "${2:-}" == pr && "${3:-}" == view ]] ;;
    *) return 1 ;;
  esac
}

bsc::shell_c_of() {
  local -a _bsc_out=()
  bsc::unwrap_cmd "$@"
  ((${#_bsc_out[@]} > 0)) || return 1
  guard::lex_shell_payload_to _bsc_nested guard::lex_basename_to "${_bsc_out[@]}"
}

bsc::check_stmt() {
  local sep="$1" prev_ok="$2" depth="$3"
  shift 3
  (($# > 0)) || return 0
  if ((depth < 2)); then
    local _bsc_nested=""
    if bsc::shell_c_of "$@"; then
      [[ "$_bsc_nested" == *';'* ]] && bsc::scan "$_bsc_nested" $((depth + 1))
    fi
  fi
  [[ "$sep" == ";" ]] || return 0
  ((prev_ok)) || return 0
  bsc::is_control_lead "$1" && return 0
  local _bsc_target=""
  if bsc::target_of "$@"; then
    bsc::block "$_bsc_target"
  fi
}

bsc::scan() {
  local LC_ALL=C s="$1" depth="$2"
  local n=${#s} i=0 ch next
  local nl=$'\n' tab=$'\t'
  local -a cur=() cur_q=() subs=()
  local tok="" has_tok=0 tok_q=0 sep="" prev_ok=0
  local all_harmless=0 no_file_redirect=1 re_fd_dup='^>&[0-9]+([[:space:];&|)]|$)'
  [[ "$depth" -eq 0 && "$TOOL_NAME" != PowerShell ]] && all_harmless=1
  local hd_delim="" hd_strip=0
  local re_hd='^<<(-?)[[:space:]]*('\''([A-Za-z0-9_.-]+)'\''|"([A-Za-z0-9_.-]+)"|\\([A-Za-z0-9_.-]+)|([A-Za-z0-9_.-]+))'

  bsc::_flush_tok() {
    if ((has_tok)); then
      cur+=("$tok")
      cur_q+=("$tok_q")
      tok=""
      has_tok=0
      tok_q=0
    fi
  }

  bsc::_flush_stmt() {
    local next_sep="$1"
    bsc::_flush_tok
    if ((${#cur[@]} > 0)); then
      local guarded=$((prev_ok && ! all_harmless))
      bsc::check_stmt "$sep" "$guarded" "$depth" "${cur[@]}"
      if ((all_harmless)) && { [[ "$next_sep" == "(" ]] || ! bsc::is_harmless_cmd "${cur[@]}"; }; then
        all_harmless=0
      fi
      if [[ "$sep" != ";" || "$guarded" -eq 0 ]] ||
        [[ "$next_sep" != "&&" && "$next_sep" != "|" ]] ||
        ! bsc::is_passthrough_cmd "${cur[@]}"; then
        prev_ok=1
        sep="$next_sep"
        if bsc::is_ps_pure_assign "${cur[@]}" ||
          { [[ ${#cur[@]} -eq 1 ]] && bsc::is_control_opener "${cur[0]}"; }; then
          prev_ok=0
        fi
      fi
      cur=()
      cur_q=()
    elif [[ "$next_sep" == "(" && "$sep" == ";" && "$prev_ok" -eq 1 ]]; then
      :
    elif [[ "$next_sep" != "$nl" || "$sep" != ";" ]]; then
      [[ "$next_sep" == "(" || "$next_sep" == "{" ]] && prev_ok=0
      sep="$next_sep"
    fi
    if ((! no_file_redirect)) || [[ "$next_sep" == "|" || "$next_sep" == "&" ]]; then
      all_harmless=0
    fi
    no_file_redirect=1
  }

  while ((i < n)); do
    ch="${s:i:1}"
    next="${s:i+1:1}"

    if [[ -n "$hd_delim" && "$ch" == "$nl" ]]; then
      guard::lex_heredoc_skip
      bsc::_flush_stmt "$nl"
      continue
    fi

    case "$ch" in
      ' ' | "$tab")
        bsc::_flush_tok
        ((i++))
        ;;
      "$nl")
        bsc::_flush_stmt "$nl"
        ((i++))
        ;;
      "'" | '"')
        tok_q=1
        guard::lex_text "$ch" "$next"
        ;;
      ';')
        if [[ "$next" == ';' || "$next" == '&' ]]; then
          bsc::_flush_stmt ";;"
          prev_ok=0
          ((i += 2))
          [[ "${s:i:1}" == '&' ]] && ((i++))
        else
          bsc::_flush_stmt ";"
          ((i++))
        fi
        ;;
      '&')
        if [[ "$next" == '>' ]]; then
          no_file_redirect=0
          guard::lex_text "$ch" "$next"
        elif [[ "$next" == '&' ]]; then
          bsc::_flush_stmt "&&"
          ((i += 2))
        elif [[ "$TOOL_NAME" == PowerShell ]]; then
          bsc::_flush_tok
          cur+=("&")
          cur_q+=(0)
          ((i++))
        else
          bsc::_flush_stmt "&"
          ((i++))
        fi
        ;;
      '>')
        [[ "$tok" =~ ^[0-9]*$ && "${s:i:16}" =~ $re_fd_dup ]] || no_file_redirect=0
        guard::lex_text "$ch" "$next"
        ;;
      '|')
        if [[ "$next" == '|' ]]; then
          bsc::_flush_stmt "||"
          ((i += 2))
        elif [[ "$next" == '&' ]]; then
          bsc::_flush_stmt "|"
          ((i += 2))
        else
          bsc::_flush_stmt "|"
          ((i++))
        fi
        ;;
      '(')
        if [[ "$next" == '(' ]]; then
          all_harmless=0
          bsc::_flush_tok
          ((i += 2))
          local adepth=1
          while ((i < n && adepth > 0)); do
            if [[ "${s:i:2}" == '((' ]]; then
              ((adepth++))
              ((i += 2))
            elif [[ "${s:i:2}" == '))' ]]; then
              ((adepth--))
              ((i += 2))
            else
              ((i++))
            fi
          done
        else
          bsc::_flush_stmt "("
          ((i++))
        fi
        ;;
      ')')
        bsc::_flush_stmt ")"
        ((i++))
        ;;
      '<')
        no_file_redirect=0
        guard::lex_heredoc_open && bsc::_flush_tok
        ;;
      *) guard::lex_text "$ch" "$next" ;;
    esac
  done
  bsc::_flush_stmt ""
  if ((depth < 2 && ${#subs[@]} > 0)); then
    local sub_body
    for sub_body in "${subs[@]}"; do
      [[ "$sub_body" == *';'* ]] && bsc::scan "$sub_body" $((depth + 1))
    done
  fi
}

bsc::scan "$COMMAND" 0
bsc::emit_tel ok ""
exit 0
