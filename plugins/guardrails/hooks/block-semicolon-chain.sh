#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_BLOCK_SEMICOLON_CHAIN_ENABLED:-true}" == "true" ]] || exit 0

_HOOK_SELF="${BASH_SOURCE[0]%/*}"
[[ "$_HOOK_SELF" == "${BASH_SOURCE[0]}" ]] && _HOOK_SELF=.
# shellcheck source=abort-boundary.sh
source "$_HOOK_SELF/abort-boundary.sh"
guard::abort_boundary block-semicolon-chain PreToolUse open 0 2
# shellcheck source=hook-json.sh
source "$_HOOK_SELF/hook-json.sh" || exit 70
# shellcheck source=hook-stdin.sh
source "$_HOOK_SELF/hook-stdin.sh" || exit 70
# shellcheck source=hook-output.sh
source "$_HOOK_SELF/hook-output.sh" || exit 70
# shellcheck source=hook-telemetry.sh
source "$_HOOK_SELF/hook-telemetry.sh" || exit 70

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

bsc::emit_tel() {
  [[ -n "$start" ]] || return 0
  hook::telemetry_enabled || return 0
  local data
  hook::json_str_object_to data tool "$TOOL_NAME" form "$2"
  hook::emit_telemetry "block-semicolon-chain" "PreToolUse" "$1" "$start" "$data" "${CLAUDE_PROJECT_DIR:-}"
}

bsc::block() {
  local target="$1" fix
  if [[ "$TOOL_NAME" == PowerShell ]]; then
    # shellcheck disable=SC2016  # literal PowerShell $? variable in refusal advice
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
  # shellcheck disable=SC2016  # literal PowerShell subexpression/backtick tokens
  [[ "$rest" != *'$('* && "$rest" != *'`'* ]] || return 1
  if (($# == 1)) && [[ "$1" =~ ^\$[A-Za-z_][A-Za-z0-9_:]*=(.*)$ ]]; then
    rhs="${BASH_REMATCH[1]}"
    rhs_q="${prev_q[0]:-0}"
  elif (($# == 3)) && [[ "$1" =~ ^\$[A-Za-z_][A-Za-z0-9_:]*$ && "$2" == '=' ]]; then
    rhs="$3"
    rhs_q="${prev_q[2]:-0}"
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

bsc::_launcher_takes_arg() {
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

bsc::unwrap_cmd() {
  local -a w=("$@")
  local i=0 n=${#w[@]} tok
  while ((i < n)); do
    tok="${w[i]}"
    if [[ "$tok" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
      ((i++))
      continue
    fi
    if [[ "$tok" =~ ^([0-9]*([<>]|>>|<>|[<>]&)|&>>?)$ ]]; then
      ((i += 2))
      continue
    fi
    if [[ "$tok" =~ ^([0-9]*([<>]|>>|<>|[<>]&)|&>>?).+ ]]; then
      ((i++))
      continue
    fi
    tok="${tok##*/}"
    tok="${tok##*\\}"
    tok="${tok,,}"
    tok="${tok%.exe}"
    case "$tok" in
      '&' | '!' | '{')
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
          elif bsc::_launcher_takes_arg "$tok" "${w[i]}"; then
            ((i += 2))
          elif [[ "${w[i]}" == -* ]]; then
            ((i++))
          elif [[ "$tok" == timeout && "${w[i]}" =~ ^[0-9]+(\.[0-9]+)?[smhd]?$ ]]; then
            ((i++))
          else
            break
          fi
        done
        ;;
      *) break ;;
    esac
  done
  _bsc_out=("${w[@]:i}")
}

bsc::target_of() {
  _bsc_target=""
  local -a _bsc_out=()
  bsc::unwrap_cmd "$@"
  ((${#_bsc_out[@]} >= 2)) || return 1
  local cmd="${_bsc_out[0]}"
  cmd="${cmd##*/}"
  cmd="${cmd##*\\}"
  cmd="${cmd,,}"
  cmd="${cmd%.exe}"
  local i=1 n=${#_bsc_out[@]} sub=""
  if [[ "$cmd" == git ]]; then
    while ((i < n)); do
      case "${_bsc_out[i]}" in
        -C | -c | --git-dir | --work-tree | --namespace | --super-prefix | --config-env | --attr-source)
          ((i += 2))
          ;;
        -*)
          ((i++))
          ;;
        *)
          sub="${_bsc_out[i],,}"
          break
          ;;
      esac
    done
    case "$sub" in
      commit | push)
        _bsc_target="git $sub"
        return 0
        ;;
      *) return 1 ;;
    esac
  elif [[ "$cmd" == gh ]]; then
    while ((i < n)); do
      case "${_bsc_out[i]}" in
        -R | --repo | --hostname)
          ((i += 2))
          ;;
        -*)
          ((i++))
          ;;
        *)
          sub="${_bsc_out[i],,}"
          break
          ;;
      esac
    done
    if [[ "$sub" == pr ]]; then
      ((i++))
      local pr_sub=""
      while ((i < n)); do
        case "${_bsc_out[i]}" in
          -R | --repo | --hostname)
            ((i += 2))
            ;;
          -*)
            ((i++))
            ;;
          *)
            pr_sub="${_bsc_out[i],,}"
            break
            ;;
        esac
      done
      case "$pr_sub" in
        create | merge | edit | close | reopen | ready | comment | review | update-branch | lock | unlock)
          _bsc_target="gh pr $pr_sub"
          return 0
          ;;
        *) return 1 ;;
      esac
    fi
  fi
  return 1
}

# A setup command tests nothing, so its success says nothing about the step before the `;`.
bsc::is_setup() {
  local -a _bsc_out=()
  bsc::unwrap_cmd "$@"
  ((${#_bsc_out[@]} > 0)) || return 1
  local cmd="${_bsc_out[0]##*/}" i=1
  cmd="${cmd##*\\}"
  cmd="${cmd,,}"
  case "${cmd%.exe}" in
    cd | pushd | popd | echo | printf | cat | true | :) return 0 ;;
    git) ;;
    *) return 1 ;;
  esac
  while [[ "${_bsc_out[i]-}" == -* ]]; do
    case "${_bsc_out[i]}" in
      -C | -c | --git-dir | --work-tree | --namespace) ((i += 2)) ;;
      *) ((i++)) ;;
    esac
  done
  [[ "${_bsc_out[i]-}" == add ]]
}

bsc::shell_c_of() {
  _bsc_nested=""
  local -a _bsc_out=()
  bsc::unwrap_cmd "$@"
  ((${#_bsc_out[@]} >= 3)) || return 1
  local cmd="${_bsc_out[0]}"
  cmd="${cmd##*/}"
  cmd="${cmd##*\\}"
  cmd="${cmd,,}"
  cmd="${cmd%.exe}"
  case "$cmd" in
    bash | sh | zsh | dash | ksh | mksh | pwsh | powershell) ;;
    *) return 1 ;;
  esac
  local i=1 n=${#_bsc_out[@]} a al
  while ((i < n)); do
    a="${_bsc_out[i]}"
    al="${a,,}"
    if [[ "$cmd" == pwsh || "$cmd" == powershell ]]; then
      case "$al" in
        -command | -c)
          ((i + 1 < n)) || return 1
          _bsc_nested="${_bsc_out[i + 1]}"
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
            _bsc_nested="${_bsc_out[i + 1]}"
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

bsc::check_stmt() {
  local under="$1" depth="$2"
  shift 2
  (($# > 0)) || return 0
  if ((depth < 2)); then
    local _bsc_nested=""
    if bsc::shell_c_of "$@"; then
      [[ "$_bsc_nested" == *';'* ]] && bsc::scan "$_bsc_nested" $((depth + 1))
    fi
  fi
  ((under)) || return 0
  local _bsc_target=""
  if bsc::target_of "$@"; then
    bsc::block "$_bsc_target"
  fi
}

bsc::scan() {
  local LC_ALL=C s="$1" depth="$2"
  local n=${#s} i=0 ch next
  local nl=$'\n' tab=$'\t'
  local -a cur=() cur_q=() prev=() prev_q=()
  local tok="" has_tok=0 tok_q=0 sep="" prev_ok=0 carry=0 pipe_setup=1 under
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

  bsc::_scan_nested() {
    [[ "$1" == *';'* ]] && ((depth < 2)) && bsc::scan "$1" $((depth + 1))
    return 0
  }

  bsc::_skip_cmdsubst() {
    local sub_depth=1 sub_hd="" sub_strip=0 c2 n2 rest2 inner2 line2 cmp2 sub_from
    tok+="\$("
    ((i += 2))
    sub_from=$i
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
    bsc::_scan_nested "${s:sub_from:i-sub_from-(sub_depth == 0)}"
  }

  # An unquoted or double-quoted `...` runs as a command: append it to the token and scan its body.
  bsc::_skip_backtick() {
    local body="" c2
    tok+='`'
    has_tok=1
    ((i++))
    while ((i < n)); do
      c2="${s:i:1}"
      if [[ "$c2" == '`' ]]; then
        ((i++))
        break
      elif [[ "$c2" == "\\" && "${s:i+1:1}" == [\`\\\$] ]]; then
        body+="${s:i+1:1}"
        ((i += 2))
      else
        body+="$c2"
        ((i++))
      fi
    done
    tok+="$body\`"
    bsc::_scan_nested "$body"
  }

  bsc::_flush_stmt() {
    local next_sep="$1"
    bsc::_flush_tok
    if ((${#cur[@]} > 0)); then
      # under: this statement runs whatever the step before the `;` returned. A pipe passes that to every
      # later stage; `&&` passes it on only when the whole pipeline is setup.
      under=$carry
      [[ "$sep" == ";" && "$prev_ok" -eq 1 ]] && under=1
      bsc::is_control_lead "${cur[0]}" && under=0
      bsc::check_stmt "$under" "$depth" "${cur[@]}"
      carry=0
      if ((under)); then
        [[ "$sep" == "|" ]] || pipe_setup=1
        bsc::is_setup "${cur[@]}" || pipe_setup=0
        [[ "$next_sep" == "|" ]] && carry=1
        [[ "$next_sep" == "&&" ]] && carry=$pipe_setup
      fi
      prev=("${cur[@]}")
      prev_q=("${cur_q[@]}")
      if bsc::is_ps_pure_assign "${prev[@]}"; then
        prev_ok=0
      elif [[ ${#prev[@]} -eq 1 ]] && bsc::is_control_opener "${prev[0]}"; then
        prev_ok=0
      else
        prev_ok=1
      fi
      cur=()
      cur_q=()
      sep="$next_sep"
    elif [[ "$next_sep" == "(" && "$sep" == ";" && "$prev_ok" -eq 1 ]]; then
      :
    elif [[ "$next_sep" != "$nl" || "$sep" != ";" ]]; then
      [[ "$next_sep" == "(" || "$next_sep" == "{" ]] && prev_ok=0
      sep="$next_sep"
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
        tok_q=1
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
        tok_q=1
        ((i++))
        while ((i < n)); do
          local c="${s:i:1}"
          if [[ "$c" == '"' ]]; then
            ((i++))
            break
          elif [[ "$TOOL_NAME" != PowerShell && "$c" == '$' && "${s:i+1:1}" == '(' ]]; then
            bsc::_skip_cmdsubst
          elif [[ "$TOOL_NAME" != PowerShell && "$c" == '`' ]]; then
            bsc::_skip_backtick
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
      '`')
        if [[ "$TOOL_NAME" == PowerShell ]]; then
          tok+="$ch"
          has_tok=1
          ((i++))
        else
          bsc::_skip_backtick
        fi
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
          tok+='&>'
          has_tok=1
          ((i += 2))
          if [[ "${s:i:1}" == '>' ]]; then
            tok+='>'
            ((i++))
          fi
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
            bsc::_flush_tok
            i=$((i + ${#BASH_REMATCH[0]}))
            continue
          fi
        fi
        tok+="$ch"
        has_tok=1
        ((i++))
        ;;
      *)
        tok+="$ch"
        has_tok=1
        ((i++))
        ;;
    esac
  done
  bsc::_flush_stmt ""
}

bsc::scan "$COMMAND" 0
bsc::emit_tel ok ""
exit 0
