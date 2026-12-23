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

rex::emit_tel() {
  [[ -n "$start" ]] || return 0
  hook::telemetry_enabled || return 0
  local data
  hook::json_str_object_to data tool "$TOOL_NAME" form "$2"
  hook::emit_telemetry "block-remote-exec" "PreToolUse" "$1" "$start" "$data" "${CLAUDE_PROJECT_DIR:-}"
}

rex::block() {
  local form="$1" msg="$2"
  printf '%s\n' "$msg" >&2
  rex::emit_tel blocked "$form"
  exit 2
}

rex::basename_cmd() {
  local w="$1"
  w="${w##*/}"
  w="${w##*\\}"
  w="${w,,}"
  w="${w%.exe}"
  w="${w%.cmd}"
  w="${w%.bat}"
  _rex_cmd="$w"
}

rex::_launcher_takes_arg() {
  case "$1:$2" in
    sudo:-u | sudo:-g | sudo:-C | sudo:-D | sudo:-h | sudo:-p | sudo:-r | sudo:-t | sudo:-T | sudo:-U | sudo:-R | \
      sudo:--user | sudo:--group | sudo:--close-from | sudo:--chdir | sudo:--host | sudo:--prompt | sudo:--role | \
      sudo:--type | sudo:--command-timeout | sudo:--other-user | sudo:--chroot | \
      doas:-u | doas:-C | \
      env:-u | env:-C | env:-S | env:--unset | env:--chdir | env:--split-string | \
      nice:-n | nice:--adjustment | \
      timeout:-k | timeout:-s | timeout:--kill-after | timeout:--signal | \
      exec:-a)
      return 0
      ;;
    *) return 1 ;;
  esac
}

rex::unwrap_cmd() {
  local -a w=("$@")
  local i=0 n=${#w[@]} _rex_cmd=""
  while ((i < n)); do
    if [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
      ((i++))
      continue
    fi
    if [[ "${w[i]}" =~ ^([0-9]*([<>]|>>|<>|[<>]&)|&>>?)$ ]]; then
      ((i += 2))
      continue
    fi
    if [[ "${w[i]}" =~ ^([0-9]*([<>]|>>|<>|[<>]&)|&>>?).+ ]]; then
      ((i++))
      continue
    fi
    rex::basename_cmd "${w[i]}"
    case "$_rex_cmd" in
      '&' | '!' | '{' | if | while | until | do | then | else | elif)
        ((i++))
        ;;
      command)
        local j=$((i + 1)) lookup=0
        while ((j < n)); do
          if [[ "${w[j]}" == -- ]]; then
            ((j++))
            break
          elif [[ "${w[j]}" =~ ^-[A-Za-z]*[vV][A-Za-z]*$ ]]; then
            lookup=1
            break
          elif [[ "${w[j]}" == -* ]]; then
            ((j++))
          else
            break
          fi
        done
        ((lookup)) && break
        i=$j
        ;;
      builtin | time | exec | nohup | sudo | doas | env | nice | timeout | rtk)
        ((i++))
        while ((i < n)); do
          if [[ "${w[i]}" == -- ]]; then
            ((i++))
            break
          elif rex::_launcher_takes_arg "$_rex_cmd" "${w[i]}"; then
            ((i += 2))
          elif [[ "${w[i]}" == -* ]]; then
            ((i++))
          elif [[ "$_rex_cmd" == timeout && "${w[i]}" =~ ^[0-9]+(\.[0-9]+)?[smhd]?$ ]]; then
            ((i++))
          else
            break
          fi
        done
        ;;
      *) break ;;
    esac
  done
  _rex_out=("${w[@]:i}")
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
  local i=1 n=${#args[@]} has_no_install=0 has_pkg=0 has_p_flag=0 has_call=0 allow_unsafe_flag=0 a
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
        has_call=1
        ((i += 2))
        ;;
      --call=*)
        has_pkg=1
        has_call=1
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
    if ((! has_call && ! allow_unsafe_flag)) && rex::npx_pkgs_allowed ${pkgs[@]+"${pkgs[@]}"}; then
      return 0
    fi
    # shellcheck disable=SC2016  # literal backticks in refusal text; single-quoted so prerequisite scanner does not see a command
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

rex::is_shell_sink() {
  case "$1" in
    sh | bash | zsh | dash | ksh | mksh | pwsh | powershell) return 0 ;;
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
  if [[ "$shell" == pwsh || "$shell" == powershell ]]; then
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
      al="${a,,}"
      case "$al" in
        -file | -f)
          return 1
          ;;
        -encodedcommand | -e | -ec)
          return 1
          ;;
        -command | -c)
          ((i + 1 < n)) || return 0
          [[ "${args[i + 1]}" == - ]] && return 0
          return 1
          ;;
        -executionpolicy | -ep | -inputformat | -outputformat | -windowstyle | -workingdirectory | -wd | -settingsfile | -configurationname)
          ((i += 2))
          ;;
        -)
          return 0
          ;;
        -*)
          ((i++))
          ;;
        *)
          return 1
          ;;
      esac
    done
    return 0
  fi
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

rex::shell_c_of() {
  _rex_nested=""
  local -a args=("$@")
  ((${#args[@]} >= 3)) || return 1
  local _rex_cmd=""
  rex::basename_cmd "${args[0]}"
  rex::is_shell_sink "$_rex_cmd" || return 1
  local i=1 n=${#args[@]} a al
  while ((i < n)); do
    a="${args[i]}"
    al="${a,,}"
    if [[ "$_rex_cmd" == pwsh || "$_rex_cmd" == powershell ]]; then
      case "$al" in
        -command | -c)
          ((i + 1 < n)) || return 1
          _rex_nested="${args[i + 1]}"
          return 0
          ;;
        -executionpolicy | -ep | -inputformat | -outputformat | -windowstyle | -workingdirectory | -wd | -settingsfile | -configurationname)
          ((i += 2))
          ;;
        -*) ((i++)) ;;
        *) return 1 ;;
      esac
    else
      case "$a" in
        --) return 1 ;;
        --rcfile | --init-file)
          ((i += 2))
          ;;
        -*)
          if [[ "$a" =~ ^-[A-Za-z]*c[A-Za-z]*$ ]]; then
            ((i + 1 < n)) || return 1
            _rex_nested="${args[i + 1]}"
            return 0
          elif [[ "$a" =~ ^-[A-Za-z]*[oO]$ ]]; then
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
        *) return 1 ;;
      esac
    fi
  done
  return 1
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

  rex::_skip_cmdsubst() {
    local sub_depth=1 sub_hd="" sub_strip=0 c2 n2 rest2 inner2 line2 cmp2
    local sub_start=$((i + 2))
    tok+="\$("
    ((i += 2))
    while ((i < n && sub_depth > 0)); do
      c2="${s:i:1}"
      n2="${s:i+1:1}"
      if [[ -n "$sub_hd" && "$c2" == "$nl" ]]; then
        tok+="$nl"
        ((i++))
        while ((i < n)); do
          rest2="${s:i}"
          if [[ "$rest2" == *"$nl"* ]]; then
            line2="${rest2%%"$nl"*}"
            tok+="$line2$nl"
            i=$((i + ${#line2} + 1))
          else
            line2="$rest2"
            tok+="$line2"
            i=$n
          fi
          cmp2="$line2"
          ((sub_strip)) && cmp2="${cmp2#"${cmp2%%[!"$tab"]*}"}"
          [[ "$cmp2" == "$sub_hd" ]] && break
        done
        sub_hd=""
        sub_strip=0
        continue
      fi
      case "$c2" in
        "\\")
          if [[ "$TOOL_NAME" != PowerShell && $((i + 1)) -lt n ]]; then
            tok+="${s:i:2}"
            ((i += 2))
          else
            tok+="$c2"
            ((i++))
          fi
          ;;
        "'")
          tok+="'"
          ((i++))
          rest2="${s:i}"
          if [[ "$rest2" == *"'"* ]]; then
            inner2="${rest2%%"'"*}"
            tok+="$inner2'"
            i=$((i + ${#inner2} + 1))
          else
            tok+="$rest2"
            i=$n
          fi
          ;;
        '"')
          tok+='"'
          ((i++))
          while ((i < n)); do
            c2="${s:i:1}"
            if [[ "$c2" == '"' ]]; then
              tok+='"'
              ((i++))
              break
            elif [[ "$TOOL_NAME" != PowerShell && "$c2" == "\\" && $((i + 1)) -lt n ]]; then
              tok+="${s:i:2}"
              ((i += 2))
            elif [[ "$TOOL_NAME" == PowerShell && "$c2" == '`' && $((i + 1)) -lt n ]]; then
              tok+="${s:i:2}"
              ((i += 2))
            else
              tok+="$c2"
              ((i++))
            fi
          done
          ;;
        '<')
          if [[ "${s:i:3}" == '<<<' ]]; then
            tok+='<<<'
            ((i += 3))
          elif [[ "$n2" == '<' ]]; then
            rest2="${s:i}"
            if [[ "$rest2" =~ $re_hd ]]; then
              [[ -n "${BASH_REMATCH[1]}" ]] && sub_strip=1
              sub_hd="${BASH_REMATCH[3]}${BASH_REMATCH[4]}${BASH_REMATCH[5]}${BASH_REMATCH[6]}"
              tok+="${BASH_REMATCH[0]}"
              i=$((i + ${#BASH_REMATCH[0]}))
              continue
            fi
            tok+="$c2"
            ((i++))
          else
            tok+="$c2"
            ((i++))
          fi
          ;;
        '(')
          ((sub_depth++))
          tok+='('
          ((i++))
          ;;
        ')')
          ((sub_depth--))
          tok+=')'
          ((i++))
          ;;
        *)
          tok+="$c2"
          ((i++))
          ;;
      esac
    done
    if ((sub_depth == 0 && i - 1 > sub_start)); then
      subs+=("${s:sub_start:i-1-sub_start}")
    fi
  }

  rex::_skip_backtick() {
    local in_dq="$1" bt_body="" c2 n2
    tok+='`'
    ((i++))
    while ((i < n)); do
      c2="${s:i:1}"
      n2="${s:i+1:1}"
      if [[ "$c2" == '`' ]]; then
        tok+='`'
        ((i++))
        break
      elif [[ "$c2" == "\\" && $((i + 1)) -lt n ]]; then
        if [[ "$n2" == '$' || "$n2" == '`' || "$n2" == "\\" ]] || { ((in_dq)) && [[ "$n2" == '"' ]]; }; then
          bt_body+="$n2"
        else
          bt_body+="\\$n2"
        fi
        tok+="${s:i:2}"
        ((i += 2))
      else
        bt_body+="$c2"
        tok+="$c2"
        ((i++))
      fi
    done
    [[ -n "$bt_body" ]] && subs+=("$bt_body")
  }

  rex::_flush_stage() {
    local mode="$1"
    rex::_flush_tok
    if ((${#cur[@]} > 0)); then
      local -a _rex_out=()
      rex::unwrap_cmd "${cur[@]}"
      if ((${#_rex_out[@]} > 0)); then
        local _rex_cmd=""
        rex::basename_cmd "${_rex_out[0]}"
        if [[ "$_rex_cmd" == npx ]]; then
          rex::check_npx "${_rex_out[@]}"
        fi
        if [[ -n "$pipe_has_dl" ]] && rex::is_shell_sink "$_rex_cmd" && rex::shell_reads_stdin "$_rex_cmd" "${_rex_out[@]:1}"; then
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
          if rex::shell_c_of "${_rex_out[@]}"; then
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
      ((i++))
      local line
      while ((i < n)); do
        local rest="${s:i}"
        if [[ "$rest" == *"$nl"* ]]; then
          line="${rest%%"$nl"*}"
          i=$((i + ${#line} + 1))
        else
          line="$rest"
          i=$n
        fi
        local cmp="$line"
        ((hd_strip)) && cmp="${cmp#"${cmp%%[!"$tab"]*}"}"
        [[ "$cmp" == "$hd_delim" ]] && break
      done
      hd_delim=""
      hd_strip=0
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
      '#')
        if ((! has_tok)); then
          local rest="${s:i}"
          if [[ "$rest" == *"$nl"* ]]; then
            local cmt="${rest%%"$nl"*}"
            i=$((i + ${#cmt}))
          else
            i=$n
          fi
        else
          tok+="$ch"
          has_tok=1
          ((i++))
        fi
        ;;
      "\\")
        if [[ "$TOOL_NAME" == PowerShell ]]; then
          tok+="\\"
          has_tok=1
          ((i++))
        elif [[ "$next" == "$nl" ]]; then
          ((i += 2))
        elif ((i + 1 < n)); then
          tok+="$next"
          has_tok=1
          ((i += 2))
        else
          ((i++))
        fi
        ;;
      "'")
        has_tok=1
        ((i++))
        local rest="${s:i}"
        if [[ "$rest" == *"'"* ]]; then
          local inner="${rest%%"'"*}"
          tok+="$inner"
          i=$((i + ${#inner} + 1))
        else
          tok+="$rest"
          i=$n
        fi
        ;;
      '"')
        has_tok=1
        ((i++))
        while ((i < n)); do
          local c="${s:i:1}"
          if [[ "$c" == '"' ]]; then
            ((i++))
            break
          elif [[ "$TOOL_NAME" != PowerShell && "$c" == '$' && "${s:i+1:1}" == '(' ]]; then
            rex::_skip_cmdsubst
          elif [[ "$TOOL_NAME" != PowerShell && "$c" == '`' ]]; then
            rex::_skip_backtick 1
          elif [[ "$TOOL_NAME" != PowerShell && "$c" == "\\" && $((i + 1)) -lt n ]]; then
            tok+="${s:i+1:1}"
            ((i += 2))
          elif [[ "$TOOL_NAME" == PowerShell && "$c" == '`' && $((i + 1)) -lt n ]]; then
            tok+="${s:i+1:1}"
            ((i += 2))
          else
            tok+="$c"
            ((i++))
          fi
        done
        ;;
      '$')
        if [[ "$TOOL_NAME" != PowerShell && "$next" == "'" ]]; then
          has_tok=1
          ((i += 2))
          while ((i < n)); do
            local c="${s:i:1}"
            if [[ "$c" == "'" ]]; then
              ((i++))
              break
            elif [[ "$c" == "\\" && $((i + 1)) -lt n ]]; then
              tok+="${s:i+1:1}"
              ((i += 2))
            else
              tok+="$c"
              ((i++))
            fi
          done
        else
          tok+="$ch"
          has_tok=1
          ((i++))
        fi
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
          tok+='&>'
          has_tok=1
          ((i += 2))
          if [[ "${s:i:1}" == '>' ]]; then
            tok+='>'
            ((i++))
          fi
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
      '>')
        if [[ "$next" == '&' ]]; then
          tok+='>&'
          has_tok=1
          ((i += 2))
        else
          tok+="$ch"
          has_tok=1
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
        if [[ "$next" == '&' ]]; then
          tok+='<&'
          has_tok=1
          ((i += 2))
          continue
        fi
        if [[ "${s:i:3}" == '<<<' ]]; then
          tok+='<<<'
          has_tok=1
          ((i += 3))
          continue
        fi
        if [[ "$next" == '<' ]]; then
          local rest="${s:i}"
          if [[ "$rest" =~ $re_hd ]]; then
            [[ -n "${BASH_REMATCH[1]}" ]] && hd_strip=1
            hd_delim="${BASH_REMATCH[3]}${BASH_REMATCH[4]}${BASH_REMATCH[5]}${BASH_REMATCH[6]}"
            rex::_flush_tok
            i=$((i + ${#BASH_REMATCH[0]}))
            continue
          fi
        fi
        tok+="$ch"
        has_tok=1
        ((i++))
        ;;
      '`')
        if [[ "$TOOL_NAME" != PowerShell ]]; then
          has_tok=1
          rex::_skip_backtick 0
        else
          tok+="$ch"
          has_tok=1
          ((i++))
        fi
        ;;
      *)
        tok+="$ch"
        has_tok=1
        ((i++))
        ;;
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
