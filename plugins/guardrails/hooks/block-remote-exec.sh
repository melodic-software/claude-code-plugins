#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_REMOTE_EXEC_ENABLED:-false}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
[[ -n "${_GUARDRAILS_ABORT_BOUNDARY_LOADED:-}" ]] || source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-remote-exec PreToolUse open 0 2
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

hook::require_jq_blocking "guardrails-block-remote-exec" "block_remote_exec_enabled"

jq_rc=0
hook::jq_fields "$INPUT" '.tool_input.command' '.tool_name' || jq_rc=$?
guard::payload_verdict "$jq_rc" || exit $(($? == 3 ? 0 : 2))

COMMAND="${HOOK_JQ_FIELDS[0]}"
TOOL_NAME="${HOOK_JQ_FIELDS[1]:-Bash}"
[[ -n "$COMMAND" ]] || exit 0

MAX_COMMAND_LEN=16384
((${#COMMAND} > MAX_COMMAND_LEN)) && exit 0

_rex_low="${COMMAND,,}"
if [[ "$_rex_low" != *npx* ]]; then
  [[ "$_rex_low" == *'|'* ]] || exit 0
  [[ "$_rex_low" == *curl* || "$_rex_low" == *wget* ]] || exit 0
fi

_rex_npx_allow=()
if [[ -n "${CLAUDE_PLUGIN_OPTION_BLOCK_REMOTE_EXEC_ALLOW:-}" ]]; then
  IFS=',' read -ra _rex_split_allow <<<"$CLAUDE_PLUGIN_OPTION_BLOCK_REMOTE_EXEC_ALLOW"
  for _rex_item in "${_rex_split_allow[@]}"; do
    _rex_item="${_rex_item#"${_rex_item%%[![:space:]]*}"}"
    _rex_item="${_rex_item%"${_rex_item##*[![:space:]]}"}"
    [[ -n "$_rex_item" ]] && _rex_npx_allow+=("${_rex_item,,}")
  done
fi

rex::emit_tel() { guard::emit_form_tel block-remote-exec "$@"; }

rex::block() {
  local form="$1" msg="$2"
  printf '%s\n' "$msg" >&2
  rex::emit_tel blocked "$form"
  exit 2
}

rex::basename_to() {
  guard::lex_basename_to "$1" "$2"
  printf -v "$1" '%s' "${!1%.cmd}"
  printf -v "$1" '%s' "${!1%.bat}"
}

rex::npx_pkg_allowed() {
  local spec="${1,,}" allowed
  local re_plain='^(@[a-z0-9._-]+/[a-z0-9._-]+|[a-z0-9._-]+)@[a-z0-9._^~+-]+$'
  [[ -n "$spec" && "$spec" != *,* ]] || return 1
  for allowed in "${_rex_npx_allow[@]}"; do
    [[ "$spec" == "$allowed" ]] && return 0
    if [[ "$spec" =~ $re_plain && "${BASH_REMATCH[1]}" == "$allowed" ]]; then
      return 0
    fi
  done
  return 1
}

rex::npx_pkgs_allowed() {
  ((${#_rex_npx_allow[@]} > 0 && $# > 0)) || return 1
  local spec
  for spec in "$@"; do
    rex::npx_pkg_allowed "$spec" || return 1
  done
  return 0
}

rex::check_npx() {
  local -a args=("$@") pkgs=()
  local i=1 n=${#args[@]} has_no_install=0 has_pkg=0 has_p_flag=0 allow_unsafe_flag=0 a
  ((n > 1)) || return 0
  while ((i < n)); do
    a="${args[i]}"
    case "$a" in
      --no-install | --no)
        has_no_install=1
        ((i++))
        ;;
      --yes | -y)
        has_no_install=0
        ((i++))
        ;;
      -q | --quiet)
        ((i++))
        ;;
      --version | -v | --help | -h)
        return 0
        ;;
      --)
        if ((i + 1 < n)); then
          has_pkg=1
          ((has_p_flag)) || pkgs+=("${args[i + 1]}")
        fi
        break
        ;;
      -p | --package)
        has_pkg=1
        has_p_flag=1
        pkgs+=("${args[i + 1]-}")
        ((i += 2))
        ;;
      --package=*)
        has_pkg=1
        has_p_flag=1
        pkgs+=("${a#--package=}")
        ((i++))
        ;;
      -c | --call)
        has_pkg=1
        allow_unsafe_flag=1
        ((i += 2))
        ;;
      --call=*)
        has_pkg=1
        allow_unsafe_flag=1
        ((i++))
        ;;
      --userconfig | --prefix | --cache | --registry | -w | --workspace | --node-options)
        allow_unsafe_flag=1
        ((i += 2))
        ;;
      -*)
        allow_unsafe_flag=1
        ((i++))
        ;;
      *)
        has_pkg=1
        ((has_p_flag)) || pkgs+=("$a")
        break
        ;;
    esac
  done
  if ((has_pkg && ! has_no_install)); then
    if ((! allow_unsafe_flag)) && rex::npx_pkgs_allowed ${pkgs[@]+"${pkgs[@]}"}; then
      return 0
    fi
    rex::block "npx-auto-install" \
      'BLOCKED: `npx` without `--no-install` (or `--no`) downloads and executes remote packages on the fly. Pass `npx --no-install <cmd>` or `npx --no <cmd>` to run only a locally installed binary, install a pinned dependency first, or allow the package in `block_remote_exec_allow`.'
  fi
}

rex::is_downloader() {
  case "$1" in
    curl | wget) return 0 ;;
    *) return 1 ;;
  esac
}

rex::shell_reads_stdin() {
  local shell="$1"
  shift
  local -a args=("$@")
  local i=0 n=${#args[@]} a al
  local re_redir_bare='^([0-9]*([>]|>>|[<>]&)|&>>?)$'
  local re_redir_att='^([0-9]*([>]|>>|[<>]&)|&>>?).+'
  local re_in_bare='^(0?<|<<<)$'
  local re_in_att='^(0?<|<<<)(.+)$'
  while ((i < n)); do
    a="${args[i]}"
    if [[ "$a" =~ $re_redir_bare ]]; then
      ((i += 2))
      continue
    fi
    if [[ "$a" =~ $re_redir_att ]]; then
      ((i++))
      continue
    fi
    if [[ "$shell" == pwsh || "$shell" == powershell ]]; then
      al="${a,,}"
      case "$al" in
        -file | -f | -encodedcommand | -e | -ec)
          return 1
          ;;
        -command | -c)
          ((i + 1 < n)) || return 0
          [[ "${args[i + 1]}" == - ]] && return 0
          return 1
          ;;
        -)
          return 0
          ;;
        -*)
          guard::lex_ps_takes_arg "$al" && ((i++))
          ((i++))
          ;;
        *)
          return 1
          ;;
      esac
      continue
    fi
    if [[ "$a" =~ $re_in_bare ]]; then
      case "${args[i + 1]-}" in
        /dev/stdin | /dev/fd/0)
          i=$((i + 2))
          continue
          ;;
        *) return 1 ;;
      esac
    fi
    if [[ "$a" =~ $re_in_att ]]; then
      case "${BASH_REMATCH[2]}" in
        /dev/stdin | /dev/fd/0)
          i=$((i + 1))
          continue
          ;;
        *) return 1 ;;
      esac
    fi
    case "$a" in
      --)
        ((i + 1 < n)) || return 0
        case "${args[i + 1]}" in
          - | /dev/stdin | /dev/fd/0) return 0 ;;
          *) return 1 ;;
        esac
        ;;
      --rcfile | --init-file)
        ((i += 2))
        ;;
      -)
        return 0
        ;;
      -*)
        [[ "$a" =~ ^-[A-Za-z]*c[A-Za-z]*$ ]] && return 1
        [[ "$a" =~ ^-[A-Za-z]*s[A-Za-z]*$ ]] && return 0
        if [[ "$a" =~ ^-[A-Za-z]*[oO]$ ]]; then
          ((i += 2))
        else
          ((i++))
        fi
        ;;
      +*)
        if [[ "$a" =~ ^\+[A-Za-z]*[oO]$ ]]; then
          ((i += 2))
        else
          ((i++))
        fi
        ;;
      /dev/stdin | /dev/fd/0)
        return 0
        ;;
      *)
        return 1
        ;;
    esac
  done
  return 0
}

rex::scan() {
  local LC_ALL=C s="$1" depth="$2"
  local n=${#s} i=0 ch next
  local nl=$'\n' tab=$'\t'
  local -a cur=() subs=()
  local tok="" has_tok=0 pipe_has_dl="" last_dl="" after_pipe=0
  local hd_delim="" hd_strip=0
  local re_hd='^<<(-?)[[:space:]]*('\''([A-Za-z0-9_.-]+)'\''|"([A-Za-z0-9_.-]+)"|\\([A-Za-z0-9_.-]+)|([A-Za-z0-9_.-]+))'

  rex::_flush_tok() {
    if ((has_tok)); then
      cur+=("$tok")
      tok=""
      has_tok=0
    fi
  }

  rex::_flush_stage() {
    local mode="$1"
    rex::_flush_tok
    if ((${#cur[@]} > 0)); then
      local -a _rex_out=()
      guard::lex_unwrap_to _rex_out rex::basename_to '[&!{]|if|while|until|do|then|else|elif' "${cur[@]}"
      if ((${#_rex_out[@]} > 0)); then
        local _rex_cmd=""
        rex::basename_to _rex_cmd "${_rex_out[0]}"
        if [[ "$_rex_cmd" == npx ]]; then
          rex::check_npx "${_rex_out[@]}"
        fi
        if [[ -n "$pipe_has_dl" ]] && guard::lex_is_shell "$_rex_cmd" && rex::shell_reads_stdin "$_rex_cmd" "${_rex_out[@]:1}"; then
          rex::block "pipe-to-shell" \
            "BLOCKED: \`$pipe_has_dl\` piped directly into \`$_rex_cmd\` executes unverified remote code. Download the script to a file, inspect or verify its checksum, and run it explicitly."
        fi
        if rex::is_downloader "$_rex_cmd"; then
          last_dl="$_rex_cmd"
          [[ "$mode" == pipe ]] && pipe_has_dl="$_rex_cmd"
        else
          last_dl=""
        fi
        if ((depth < 2)); then
          local _rex_nested=""
          if guard::lex_shell_payload_to _rex_nested rex::basename_to "${_rex_out[@]}"; then
            rex::scan "$_rex_nested" $((depth + 1))
          fi
        fi
      fi
      cur=()
      case "$mode" in
        pipe)
          after_pipe=1
          ;;
        rparen)
          after_pipe=0
          ;;
        *)
          pipe_has_dl=""
          last_dl=""
          after_pipe=0
          ;;
      esac
    else
      case "$mode" in
        pipe)
          [[ -z "$pipe_has_dl" && -n "$last_dl" ]] && pipe_has_dl="$last_dl"
          after_pipe=1
          ;;
        nl)
          if ((! after_pipe)); then
            pipe_has_dl=""
            last_dl=""
          fi
          ;;
        lparen) ;;
        rparen)
          after_pipe=0
          ;;
        *)
          pipe_has_dl=""
          last_dl=""
          after_pipe=0
          ;;
      esac
    fi
  }

  while ((i < n)); do
    ch="${s:i:1}"
    next="${s:i+1:1}"

    if [[ -n "$hd_delim" && "$ch" == "$nl" ]]; then
      guard::lex_heredoc_skip
      rex::_flush_stage nl
      continue
    fi

    case "$ch" in
      ' ' | "$tab")
        rex::_flush_tok
        ((i++))
        ;;
      "$nl")
        rex::_flush_stage nl
        ((i++))
        ;;
      '|')
        if [[ "$next" == '|' ]]; then
          rex::_flush_stage sep
          ((i += 2))
        elif [[ "$next" == '&' ]]; then
          rex::_flush_stage pipe
          ((i += 2))
        else
          rex::_flush_stage pipe
          ((i++))
        fi
        ;;
      ';')
        rex::_flush_stage sep
        ((i++))
        [[ "$next" == ';' || "$next" == '&' ]] && ((i++))
        ;;
      '&')
        if [[ "$next" == '>' ]]; then
          guard::lex_text "$ch" "$next"
        elif [[ "$next" == '&' ]]; then
          rex::_flush_stage sep
          ((i += 2))
        elif [[ "$TOOL_NAME" == PowerShell ]]; then
          rex::_flush_tok
          cur+=("&")
          ((i++))
        else
          rex::_flush_stage sep
          ((i++))
        fi
        ;;
      '(')
        rex::_flush_stage lparen
        ((i++))
        ;;
      ')')
        rex::_flush_stage rparen
        ((i++))
        ;;
      '<')
        guard::lex_heredoc_open && rex::_flush_tok
        ;;
      *) guard::lex_text "$ch" "$next" ;;
    esac
  done
  rex::_flush_stage sep
  if ((depth < 2 && ${#subs[@]} > 0)); then
    local sub_body
    for sub_body in "${subs[@]}"; do
      rex::scan "$sub_body" $((depth + 1))
    done
  fi
}

rex::scan "$COMMAND" 0
rex::emit_tel ok ""
exit 0
