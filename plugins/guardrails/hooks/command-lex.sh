# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: s, i, n, nl, tab, re_hd and TOOL_NAME come from the scan that calls these

# shellcheck source=hook-shell-words.sh
[[ -n "${_RG_PRELOADED:-}" ]] || source "$_HOOK_SELF/hook-shell-words.sh" || exit 70

guard::launcher_takes_arg() {
  case "$1:$2" in
    sudo:-u | sudo:-g | sudo:-C | sudo:-D | sudo:-h | sudo:-p | sudo:-r | sudo:-t | sudo:-T | sudo:-U | sudo:-R | \
      sudo:--user | sudo:--group | sudo:--close-from | sudo:--chdir | sudo:--host | sudo:--prompt | sudo:--role | \
      sudo:--type | sudo:--command-timeout | sudo:--other-user | sudo:--chroot | \
      doas:-u | doas:-C | \
      env:-a | env:-u | env:-C | env:--argv0 | env:--unset | env:--chdir | \
      nice:-n | nice:--adjustment | \
      timeout:-k | timeout:-s | timeout:--kill-after | timeout:--signal | \
      exec:-a)
      return 0
      ;;
    *) return 1 ;;
  esac
}

guard::lex_basename_to() {
  local __lex_word="${2##*/}"
  __lex_word="${__lex_word##*\\}"
  __lex_word="${__lex_word,,}"
  printf -v "$1" '%s' "${__lex_word%.exe}"
}

guard::lex_is_shell() {
  [[ "$1" =~ ^(sh|bash|zsh|dash|ksh|mksh|pwsh|powershell)$ ]]
}

guard::lex_ps_takes_arg() {
  case "$1" in
    -executionpolicy | -ep | -inputformat | -outputformat | -windowstyle | -workingdirectory | -wd | -settingsfile | -configurationname) return 0 ;;
    *) return 1 ;;
  esac
}

guard::lex_env_split() {
  local rest="$1" text="" unit
  local re="^([[:space:]]|[^[:space:]'\"\\]+|'([^'\\]|[\\].)*'|\"([^\"\\]|[\\].)*\"|[\\].)"
  while [[ "$rest" =~ $re ]]; do
    unit="${BASH_REMATCH[0]}"
    rest="${rest:${#unit}}"
    case "$unit" in
      "\\c"*) break ;;
      [[:space:]] | "\\_") unit=" " ;;
      "'"*) unit="${unit//"\\'"/"'\\''"}" ;;
      "#"*) [[ -n "$text" && "$text" != *" " ]] || break ;;
      *) ;;
    esac
    text+="$unit"
  done
  hook::env_s_split "$text"
}

# shellcheck disable=SC2034 # false-positive: merge-guard.sh reads GUARD_LEX_CHDIR
guard::lex_unwrap_to() {
  local -n __lex_out="$1"
  local basename_to="$2" re_skip="^($3)$"
  shift 3
  local -a w=("$@")
  local i=0 n=${#w[@]} tok split split_end=0 launcher=env
  local re_split='^(-[i0v]*S|--s[a-z-]*(=|$))(.*)$'
  GUARD_LEX_CHDIR=0
  while ((i < n)); do
    tok="${w[i]}"
    if ((i < split_end)) && [[ "$tok" == *=* || "${tok##*/}" == *"\${"* ]]; then
      tok="$launcher"
    elif [[ "$tok" =~ ^([0-9]*([<>]|>>|<>|[<>]&)|&>>?)$ ]]; then
      ((i += 2))
      continue
    elif [[ "$tok" =~ ^([A-Za-z_][A-Za-z0-9_]*=|([0-9]*[<>]|&>).) ]]; then
      ((i++))
      continue
    fi
    "$basename_to" tok "$tok"
    if [[ "$tok" =~ $re_skip ]]; then
      ((i++))
      continue
    fi
    case "$tok" in
      command)
        local j=$((i + 1))
        while ((j < n)) && [[ "${w[j]}" == -* ]]; do
          [[ "${w[j]}" =~ ^-[A-Za-z]*[vV][A-Za-z]*$ ]] && break 2
          ((j++))
          [[ "${w[j - 1]}" != -- ]] || break
        done
        i=$j
        ;;
      builtin | time | exec | nohup | sudo | doas | env | nice | timeout | rtk)
        launcher="$tok"
        while ((++i < n)); do
          if [[ "${w[i]}" == -- ]]; then
            ((i++))
            break
          fi
          [[ "$tok:${w[i]}" =~ ^(env:-C|sudo:-D|(env|sudo):--chdir) ]] && GUARD_LEX_CHDIR=1
          if [[ "$tok" == env && "${w[i]}" =~ $re_split ]]; then
            split="${BASH_REMATCH[3]}"
            [[ -n "$split${BASH_REMATCH[2]}" ]] || split="${w[++i]-}"
            guard::lex_env_split "$split"
            ((split_end = ${#HOOK_ENV_S_WORDS[@]} + (split_end > i ? split_end - i : 1)))
            w=(env ${HOOK_ENV_S_WORDS[@]+"${HOOK_ENV_S_WORDS[@]}"} "${w[@]:i+1}")
            i=0 n=${#w[@]}
          elif guard::launcher_takes_arg "$tok" "${w[i]}"; then
            ((i++))
          elif [[ "${w[i]}" != -* ]]; then
            [[ "$tok" == timeout && "${w[i]}" =~ ^[0-9]+(\.[0-9]+)?[smhd]?$ ]] || break
          fi
        done
        ;;
      *) break ;;
    esac
  done
  __lex_out=("${w[@]:i}")
}

guard::lex_shell_payload_to() {
  local __lex_dest="$1" basename_to="$2" cmd=""
  shift 2
  local -a args=("$@")
  "$basename_to" cmd "${args[0]}"
  guard::lex_is_shell "$cmd" || return 1
  local i n=${#args[@]} a found
  for ((i = 1; i < n; i++)); do
    a="${args[i]}" found=0
    if [[ "$cmd" == pwsh || "$cmd" == powershell ]]; then
      [[ "$a" == -* ]] || return 1
      a="${a,,}"
      [[ "$a" != -command && "$a" != -c ]] || found=1
      guard::lex_ps_takes_arg "$a" && ((i++))
    elif [[ "$a" != [-+]* || "$a" == -- ]]; then
      return 1
    elif [[ "$a" =~ ^-[A-Za-z]*c[A-Za-z]*$ ]]; then
      found=1
    elif [[ "$a" == --rcfile || "$a" == --init-file || "$a" =~ ^[-+][A-Za-z]*[oO]$ ]]; then
      ((i++))
    fi
    if ((found)); then
      ((i + 1 < n)) || return 1
      printf -v "$__lex_dest" '%s' "${args[i + 1]}"
      return 0
    fi
  done
  return 1
}

guard::lex_run() {
  local run="${s:i:256}"
  run="${run%%["$2"]*}"
  [[ -n "$run" ]] || run="$1"
  tok+="$run"
  ((i += ${#run}))
}

guard::lex_skip_cmdsubst() {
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
        if [[ "$TOOL_NAME" != PowerShell && $((i + 1)) -lt "$n" ]]; then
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
          elif [[ "$TOOL_NAME" != PowerShell && "$c2" == "\\" && $((i + 1)) -lt "$n" ]]; then
            tok+="${s:i:2}"
            ((i += 2))
          elif [[ "$TOOL_NAME" == PowerShell && "$c2" == '`' && $((i + 1)) -lt "$n" ]]; then
            tok+="${s:i:2}"
            ((i += 2))
          else
            guard::lex_run "$c2" '"\`'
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
      *) guard::lex_run "$c2" "$nl\\'\"<()" ;;
    esac
  done
  if ((sub_depth == 0 && i - 1 > sub_start)); then
    subs+=("${s:sub_start:i-1-sub_start}")
  fi
}

guard::lex_skip_backtick() {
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
    elif [[ "$c2" == "\\" && $((i + 1)) -lt "$n" ]]; then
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

guard::lex_text() {
  if [[ "$1" != ["#\\'\"\$&>\`"] ]]; then
    has_tok=1
    guard::lex_run "$1" " $tab$nl#\\'\"\$|;&><()\`"
    return
  fi
  local rest c esc="\\"
  [[ "$TOOL_NAME" != PowerShell ]] || esc='`'
  if [[ "$1" == '#' ]] && ((! has_tok)); then
    rest="${s:i}"
    rest="${rest%%"$nl"*}"
    ((i += ${#rest}))
    return
  elif [[ "$1" == "\\" && "$esc" == "\\" ]]; then
    ((i += 2))
    ((i <= n)) && [[ "$2" != "$nl" ]] || return
    tok+="$2"
    has_tok=1
    return
  fi
  has_tok=1
  case "$esc$1$2" in
    "\\\`"*) guard::lex_skip_backtick 0 ;;
    ?"'"*)
      ((i++))
      rest="${s:i}"
      rest="${rest%%"'"*}"
      tok+="$rest"
      ((i += ${#rest} + 1))
      ;;
    ?'"'*)
      ((i++))
      while ((i < n)); do
        c="${s:i:1}"
        if [[ "$c" == '"' ]]; then
          ((i++))
          break
        elif [[ "$c" == "$esc" ]] && ((i + 1 < n)); then
          tok+="${s:i+1:1}"
          ((i += 2))
        elif [[ "$esc" == "\\" && "$c" == '$' && "${s:i+1:1}" == '(' ]]; then
          guard::lex_skip_cmdsubst
        elif [[ "$esc" == "\\" && "$c" == '`' ]]; then
          guard::lex_skip_backtick 1
        else
          guard::lex_run "$c" '\"$`'
        fi
      done
      ;;
    "\\\$'")
      ((i++))
      while ((++i < n)); do
        c="${s:i:1}"
        [[ "$c" != "'" ]] || break
        if [[ "$c" == "\\" ]] && ((i + 1 < n)); then
          ((i++))
          c="${s:i:1}"
        fi
        tok+="$c"
      done
      ((i++))
      ;;
    ?'&>' | ?'>&')
      tok+="$1$2"
      ((i += 2))
      [[ "$1${s:i:1}" == '&>' ]] || return
      tok+='>'
      ((i++))
      ;;
    *)
      tok+="$1"
      ((i++))
      ;;
  esac
}

guard::lex_heredoc_open() {
  local rest="${s:i}" op='<'
  if [[ "$rest" == '<<'* && "$rest" =~ $re_hd ]]; then
    [[ -n "${BASH_REMATCH[1]}" ]] && hd_strip=1
    hd_delim="${BASH_REMATCH[3]}${BASH_REMATCH[4]}${BASH_REMATCH[5]}${BASH_REMATCH[6]}"
    ((i += ${#BASH_REMATCH[0]}))
    return 0
  fi
  [[ "$rest" != '<&'* ]] || op='<&'
  [[ "$rest" != '<<<'* ]] || op='<<<'
  tok+="$op"
  has_tok=1
  ((i += ${#op}))
  return 1
}

guard::lex_heredoc_skip() {
  local rest line
  ((i++))
  while ((i < n)); do
    rest="${s:i}"
    line="${rest%%"$nl"*}"
    ((i += ${#line} + 1))
    ((hd_strip)) && line="${line#"${line%%[!"$tab"]*}"}"
    [[ "$line" == "$hd_delim" ]] && break
  done
  hd_delim="" hd_strip=0
}
