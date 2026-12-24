# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: s, i, n, nl, tab, re_hd and TOOL_NAME come from the scan that calls these

guard::launcher_takes_arg() {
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
