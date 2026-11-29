#!/usr/bin/env bash
set -uo pipefail

CAP=4
input=$(cat)
[[ "$input" == *--test* ]] || exit 0
command -v jq >/dev/null 2>&1 || exit 0
cmd=$(jq -r '.tool_input.command // empty' <<<"$input" 2>/dev/null) || exit 0

refuse() {
  printf 'BLOCKED: %s. Run node suites with --test-concurrency=%s or lower (AGENTS.md "Running tests locally"): this host is shared by many sessions.\n' "$1" "$CAP" >&2
  exit 2
}

node_cmd='^[[:space:]]*(([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|env|exec|time|command|do|then|else|!)[[:space:]]+)*([^[:space:]]*/)?node[[:space:]]'
cap_arg='--test-concurrency[=[:space:]]+([0-9]+)'
bare_test='[[:space:]]--test([[:space:]]|$)'
file_arg='[^[:space:]]+\.[cm]?[jt]s([[:space:]]|$)'

check_invocation() {
  [[ "$1" =~ $node_cmd ]] || return 0
  if [[ "$1" =~ $cap_arg ]]; then
    local n=$((10#${BASH_REMATCH[1]}))
    ((n == 0)) && refuse "--test-concurrency=0 runs one test process per core"
    ((n > CAP)) && refuse "--test-concurrency=$n is above the cap of $CAP"
    return 0
  fi
  [[ "$1" =~ $bare_test ]] && ! [[ "$1" =~ $file_arg ]] &&
    refuse "node --test with no test file and no --test-concurrency runs every discovered file, one process per core"
  return 0
}

[[ "$cmd" == *node* ]] || exit 0
LC_ALL=C

nl=$'\n' text_sep=$'[;&|()`\n]'
segments='' stack='' heredocs=() i=0 len=${#cmd}
while ((i < len)); do
  c=${cmd:i:1} top=${stack: -1}
  if [[ "$top" == D ]]; then
    case "$c" in
      \\) n=${cmd:i+1:1} && segments+=${n//$text_sep/_} && ((i += 2)) && continue ;;
      '"') stack=${stack%?} ;;
      '`') stack+=B segments+=$nl ;;
      '$') [[ "${cmd:i+1:1}" == '(' ]] && stack+=C segments+=$nl && ((++i)) || segments+=$c ;;
      *) segments+=${c//$text_sep/_} ;;
    esac
    ((i++))
    continue
  fi
  case "$c" in
    \\) n=${cmd:i+1:1} && segments+=${n//$text_sep/_} && ((i += 2)) && continue ;;
    "'")
      q=${cmd:i+1} q=${q%%\'*}
      segments+=${q//$text_sep/_}
      ((i += ${#q} + 2))
      continue
      ;;
    '"') stack+=D ;;
    '`') [[ "$top" == B ]] && stack=${stack%?} segments+="$nl"'_ ' || stack+=B segments+=$nl ;;
    '$') [[ "${cmd:i+1:1}" == '(' ]] && stack+=C segments+=$nl && ((++i)) || segments+=$c ;;
    '(') stack+=C segments+=$nl ;;
    ')')
      [[ "$top" == C ]] && stack=${stack%?}
      segments+="$nl"'_ '
      ;;
    ';' | '&' | '|') segments+=$nl ;;
    '<')
      if [[ "${cmd:i:3}" == '<<<' ]]; then
        segments+='<<<'
        ((i += 3))
        continue
      elif [[ "${cmd:i:2}" != '<<' ]]; then
        segments+=$c
      else
        rest=${cmd:i+2} rest=${rest#-} rest=${rest#"${rest%%[! $'\t']*}"}
        word=${rest%%[$' \t\n;&|()<>']*}
        i=$((len - ${#rest} + ${#word}))
        word=${word//[\'\"\\]/}
        heredocs+=("$word") segments+=' '
        continue
      fi
      ;;
    "$nl")
      segments+=$nl
      for delim in "${heredocs[@]}"; do
        while ((i < len)); do
          line=${cmd:i+1} line=${line%%"$nl"*} start=$((i + 1))
          ((i += ${#line} + 1))
          body=${line#"${line%%[! $'\t']*}"}
          [[ "$body" == "$delim" ]] && break
          if [[ "$body" == "$delim)"* ]]; then
            i=$((start + ${#line} - ${#body} + ${#delim} - 1))
            break
          fi
        done
      done
      heredocs=()
      ;;
    *) segments+=$c ;;
  esac
  ((i++))
done

while IFS= read -r segment; do
  check_invocation "$segment"
done <<<"$segments"
exit 0
