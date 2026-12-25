# shellcheck shell=bash

[[ -n "${_GUARDRAILS_PS_GIT_READS_LOADED:-}" ]] && return 0
_GUARDRAILS_PS_GIT_READS_LOADED=1

PS_CODE_MEMBER_RE='(\.|::)[[:space:]]*(invoke[a-z0-9_]*|setenvironmentvariable|expandstring|newscriptblock|addscript|addcommand|start|run|exec|shellexecute|write[a-z0-9_]*|append[a-z0-9_]*|create[a-z0-9_]*|openwrite|copy|move|replace|save)[[:space:]]*\(|(scriptblock|powershell|(system\.)?(io\.)?(file|fileinfo|streamwriter|filestream))\][[:space:]]*::'
PS_FILE_LAUNCH_RE='(^|[[:space:];|&({])(pwsh|powershell)([.]exe)?([[:space:]]+-(nop|noprofile|nologo|noni|noninteractive|sta|mta|(ep|ex|executionpolicy|w|windowstyle)[[:space:]]+[a-z]+))*[[:space:]]+-(f|file)[[:space:]]+([^-[:space:]$(;'\''"|&})][^[:space:];|&})]*|'\''[^-'\''][^'\'']*'\''|"([^-"$][^"]*|[^-"]*[\/][^"]*)")'
PS_COMPUTED_MEMBER_RE='(^|[^.])(\.|::)[[:space:]]*\('
PS_GREP_PAGER_RE='^(-[^-ABCOefm]*O|--op)'

ps::_note_span_code() {
  local rest="$1" i depth
  while [[ "$rest" == *'$('* ]]; do
    rest="${rest#*'$('}"
    depth=1
    i=0
    while ((i < ${#rest})); do
      case "${rest:i:1}" in
        "'" | '"')
          ps::_skip_quote_to i "$rest" "$i"
          continue
          ;;
        '#')
          i=${#rest}
          break
          ;;
        '(') depth=$((depth + 1)) ;;
        ')')
          depth=$((depth - 1))
          ((depth)) || break
          ;;
        *) ;;
      esac
      i=$((i + 1))
    done
    ((depth == 0)) || PS_QUOTED_SPAN_UNCLOSED=1
    PS_QUOTED_SPAN_CODE+=" ; ${rest:0:i}"
    rest="${rest:i}"
  done
}

ps::_opaque_with_code_to() {
  local __oc_text __oc_code
  PS_QUOTED_SPAN_UNCLOSED=0
  ps::opaque_quoted_spans_to __oc_text "$2"
  while [[ -n "$PS_QUOTED_SPAN_CODE" ]]; do
    ps::opaque_quoted_spans_to __oc_code "$PS_QUOTED_SPAN_CODE"
    __oc_text+=" ; $__oc_code"
  done
  printf -v "$1" '%s' "$__oc_text"
  ((PS_QUOTED_SPAN_UNCLOSED == 0))
}

ps::_is_plain_word() {
  [[ "$1" =~ ^[a-z0-9_.:\\/~*?-]+$ ]]
}

ps::_operands_plain_to() {
  local __op_out="$1" __op_a __op_name __op_val __op_depth __op_lit=0 __op_skip=0 __op_rc=0
  shift
  while (($#)); do
    __op_a="$1"
    shift
    [[ "$__op_a" == ';' ]] && break
    if ((__op_skip)); then
      __op_skip=0
      if [[ "$__op_a" == '(' ]]; then
        __op_depth=1
        while (($# && __op_depth > 0)); do
          [[ "$1" == '(' ]] && __op_depth=$((__op_depth + 1))
          [[ "$1" == ')' ]] && __op_depth=$((__op_depth - 1))
          shift
        done
      fi
      continue
    fi
    case "$__op_a" in
      ')') break ;;
      -*)
        __op_name="${__op_a#-}"
        __op_val=""
        if [[ "$__op_name" == *:* ]]; then
          __op_val="${__op_name#*:}"
          __op_name="${__op_name%%:*}"
        fi
        if [[ "$__op_name" == va* ]]; then
          [[ -n "$__op_val" ]] || __op_skip=1
        elif [[ -n "$__op_val" ]]; then
          ps::_is_plain_word "$__op_val" || __op_rc=1
          __op_lit=$((__op_lit + 1))
        fi
        ;;
      *)
        ps::_is_plain_word "$__op_a" || __op_rc=1
        __op_lit=$((__op_lit + 1))
        ;;
    esac
  done
  printf -v "$__op_out" '%s' "$__op_lit"
  return "$__op_rc"
}

ps::has_unprovable_env_write() {
  local IFS=$' \t\n'
  local recovered="${1//\`/}" lc opaque s ch head a k j n nlit env_lhs write_head=0 dyn_cd=0
  local -a t=()
  lc="${recovered,,}"
  local env_assign='\$\{?env:[^[:space:]=]+[[:space:]]*((\?\?|[-+*/%])?=)'
  [[ "$lc" =~ $env_assign ]] && return 0
  ps::call_target_is_bare_computed "$recovered" && return 0
  ps::_opaque_with_code_to opaque "$recovered" || return 0
  opaque="${opaque,,}"
  [[ "$opaque" =~ $PS_CODE_MEMBER_RE || "$opaque" =~ $PS_COMPUTED_MEMBER_RE ]] && return 0
  for s in "$lc" "$opaque"; do
    s="${s//\$\{env:/}"
    s="${s//\$env:/}"
    [[ "$s" == *env:* || "$s" == *environment:* || "$s" == *function:* || "$s" == *alias:* ]] && return 0
  done
  [[ "$opaque" == *'[ref]'* || "$opaque" =~ (\.|::)[[:space:]]*[\$_{][\$a-z0-9_{}:]*\( ]] && return 0
  s="$opaque"
  while [[ "$s" =~ ^(.*)\$\{env:([^\}]*)\}(.*)$ ]]; do
    s="${BASH_REMATCH[1]}\$env:${BASH_REMATCH[2]}${BASH_REMATCH[3]}"
  done
  for ch in ';' '|' '&' '{' '}' $'\n'; do s="${s//"$ch"/ ; }"; done
  for ch in '(' ')' ',' '='; do s="${s//"$ch"/ $ch }"; done
  read -ra t <<<"$s"
  n=${#t[@]}
  for ((k = 0; k < n; k++)); do
    if ((k == 0)) || [[ "${t[k - 1]}" == ';' || "${t[k - 1]}" == '(' ]]; then
      env_lhs=0
      for ((j = k; j < n; j++)); do
        case "${t[j]}" in
          *'$env:'*) env_lhs=1 ;;
          '$'* | '['* | ',' | '(' | ')') ;;
          '=' | in)
            ((env_lhs)) && return 0
            break
            ;;
          *) break ;;
        esac
      done
    fi
    head="${t[k]}"
    [[ "$head" =~ ^_q_([.][a-z]+)?$ && ("$head" == _q_ || "${t[k + 1]-}" == '(') ]] && continue
    [[ "$head" =~ ^[a-z0-9_.:\\/~*?-]*_q_[a-z0-9_.:\\/~*?-]*$ ]] && return 0
    [[ "$head" =~ ^[a-z0-9_.]+\\([a-z-]+)$ ]] && head="${BASH_REMATCH[1]}"
    a="${t[k + 1]-;}"
    case "$head" in
      function | filter | set-alias | sal | new-alias | nal | add-type | new-psdrive | ndr | mount | invoke-command | icm) return 0 ;;
      env | env.exe | */env | */env.exe | *\\env | *\\env.exe) return 0 ;;
      set-location | sl | cd | chdir | push-location | pushd) ps::_operands_plain_to nlit "${t[@]:k+1}" && ((nlit)) || dyn_cd=1 ;;
      foreach-object | foreach | '%') [[ "$a" == ';' || "$a" == '(' || ("$a" == -* && "$a" != -m*) ]] || return 0 ;;
      set-item | si | new-item | ni | mkdir | md | set-content | sc | add-content | ac | copy-item | cpi | copy | cp | move-item | mi | move | mv | rename-item | rni | ren | set-itemproperty | sp | new-itemproperty | copy-itemproperty | cpp | move-itemproperty | mp | rename-itemproperty | rnp)
        write_head=1
        ps::_operands_plain_to nlit "${t[@]:k+1}" && ((nlit)) || return 0
        ;;
      *) ;;
    esac
  done
  ((write_head && dyn_cd))
}

ps::_may_write_script() {
  local s="$1" has_launch="${2:-0}" r t_scan seg head m0 m1
  local re_mem='(\.|::)[[:space:]]*(write|append|create|open|copy|move|replace|flush|save)[a-z0-9_]*[[:space:]]*\('
  local re_null='[0-9*]*>(&[0-9]|>[[:space:]]*\$null|[[:space:]]*\$null)'
  local re_amp_blk='(^|[[:space:];|({])&[[:space:]]*\{'
  local re_any_type='\[([a-z0-9_.]+)\][[:space:]]*::'
  local re_safe_type_name='^(math|system\.math|datetime|system\.datetime|timespan|guid|path|io\.path|system\.io\.path|string|char|int|int32|int64|double|decimal|bool|regex)$'
  local re_assign='^(\[[]a-z0-9_.[]+\][[:space:]]*)?\$\{?[a-z0-9_:]+\}?[[:space:]]*(\?\?|[-+*/%])?=(.*)$'
  local re_kv='^[a-z_][a-z0-9_]*[[:space:]]*=(.*)$'
  local re_foreach_in='^\$\{?[a-z0-9_:]+\}?[[:space:]]+in[[:space:]]+(.*)$'
  local re_safe='^(git|git\.exe|pwsh|pwsh\.exe|powershell|powershell\.exe|set-location|sl|cd|chdir|push-location|pushd|pop-location|popd|write-host|write-output|write-verbose|write-warning|write-information|echo|where-object|where|\?|foreach-object|foreach|%|select-object|select|select-string|sls|measure-object|measure|sort-object|sort|group-object|group|compare-object|diff|test-path|get-[a-z0-9-]+|gi|gci|ls|dir|gc|cat|type|gl|pwd|split-path|join-path|resolve-path|convert-path|convertfrom-json|convertto-json|convertfrom-csv|convertto-csv|out-string|out-null|format-table|ft|format-list|fl|format-wide|fw|invoke-scriptanalyzer|if|else|elseif|for|while|do|switch|try|catch|finally|return|exit|break|continue)$'
  local re_interp='^(python[0-9.]*|py|pypy[0-9.]*|node(js)?[0-9.]*|deno|bun|perl[0-9.]*|ruby[0-9.]*|php[0-9.]*|lua[0-9.]*|awk|gawk|mawk|nawk|bash|sh|zsh|dash|ksh|fish|cmd|wsl|wscript|cscript|mshta|rundll32|regsvr32|schtasks|curl|wget|iwr|invoke-webrequest|irm|invoke-restmethod|uv|uvx|npx|eval|exec|env|xargs|parallel|sudo|doas|timeout)(\.exe)?$'
  [[ "$s" =~ $re_mem ]] && return 0
  t_scan="$s"
  while [[ "$t_scan" =~ $re_any_type ]]; do
    m0="${BASH_REMATCH[0]}"
    m1="${BASH_REMATCH[1]}"
    [[ "$m1" =~ $re_safe_type_name ]] || return 0
    t_scan="${t_scan/"$m0"/ }"
  done
  [[ "$t_scan" == *'::'* ]] && return 0
  r="$s"
  while [[ "$r" =~ $re_null ]]; do r="${r/"${BASH_REMATCH[0]}"/ }"; done
  ((has_launch)) && [[ "$r" == *'>'* ]] && return 0
  r="${r//&&/ ; }"
  while [[ "$r" =~ $re_amp_blk ]]; do r="${r/"${BASH_REMATCH[0]}"/${BASH_REMATCH[1]}\{}"; done
  [[ "$r" == *'&'* ]] && return 0
  r="${r//@(/ ; }"
  r="${r//\$(/ ; }"
  for seg in ';' '|' '{' '}' '(' ')' $'\n'; do r="${r//"$seg"/ $'\n' }"; done
  while IFS= read -r seg; do
    seg="${seg#"${seg%%[![:space:]]*}"}"
    [[ -n "$seg" ]] || continue
    while :; do
      if [[ "$seg" =~ $re_assign ]]; then
        seg="${BASH_REMATCH[3]}"
      elif [[ "$seg" =~ $re_kv ]]; then
        seg="${BASH_REMATCH[1]}"
      else
        break
      fi
      seg="${seg#"${seg%%[![:space:]]*}"}"
    done
    [[ -n "$seg" ]] || continue
    if [[ "$seg" =~ $re_foreach_in ]]; then
      seg="${BASH_REMATCH[1]}"
      seg="${seg#"${seg%%[![:space:]]*}"}"
      [[ -n "$seg" ]] || continue
    fi
    head="${seg%%[[:space:]]*}"
    [[ "$head" == '$'* || "$head" == _q_* || "$head" == -* || "$head" =~ ^([0-9]|\+[0-9]*$|\.[a-z_][a-z0-9_.]*$) || "$head" == '@' || "$head" == *'::'* ]] && continue
    [[ "$head" =~ $re_safe ]] && continue
    ((has_launch)) && return 0
    [[ "$head" == '.' || "$head" == */* || "$head" == *\\* || "$head" == *.ps1 || "$head" == *.psm1 || "$head" == *.psd1 || "$head" == *.bat || "$head" == *.cmd || "$head" == *.sh || "$head" == *.exe ]] && return 0
    [[ "$head" =~ $re_interp ]] && return 0
  done <<<"$r"
  return 1
}

ps::git_command_is_interrogation_only() {
  local recovered="${1//\`/}" lc opaque s gscan tok ch i k j m sub next n_probe=0 n_git=0 has_launch=0
  local -a toks=() seps=()
  lc="${recovered,,}"
  ps::has_unprovable_env_write "$1" && return 1
  ps::has_dynamic_invocation "$1" && return 1
  ps::_opaque_with_code_to opaque "$recovered" || return 1
  [[ "$lc" =~ $PS_FILE_LAUNCH_RE ]] && has_launch=1
  ps::_may_write_script "${opaque,,}" "$has_launch" && return 1
  s="$lc"
  while [[ "$s" =~ $PS_FILE_LAUNCH_RE ]]; do s="${s/"${BASH_REMATCH[0]}"/ ; }"; done
  ps::has_launcher "$s" && return 1
  ps::call_target_is_interpolating_string "$recovered" && return 1
  [[ "$lc" =~ [\'\"]--output(=|[\'\"]) ]] && return 1
  s="$lc"
  # shellcheck disable=SC2154 # false-positive: set by ps-command.sh, which sources this file
  while [[ "$s" =~ $PS_GIT_WORD_RE ]]; do
    n_probe=$((n_probe + 1))
    s="${s#*"${BASH_REMATCH[0]}"}"
  done
  ((n_probe > 0)) || return 1
  tok=""
  for ((i = 0; i < ${#opaque}; i++)); do
    ch="${opaque:i:1}"
    case "$ch" in
      $'\n' | ';' | '|' | '&' | '{' | '}' | '(' | ')' | ',')
        [[ -n "$tok" ]] && toks+=("$tok")
        tok=""
        seps[${#toks[@]}]="$ch"
        toks+=(';')
        ;;
      [[:space:]] | '=')
        [[ -n "$tok" ]] && toks+=("$tok")
        tok=""
        ;;
      *) tok+="$ch" ;;
    esac
  done
  [[ -n "$tok" ]] && toks+=("$tok")
  for ((k = 0; k < ${#toks[@]}; k++)); do
    [[ "${toks[k],,}" =~ (^|[/\\:])git([.]exe)?$ ]] || continue
    ((k == 0)) || [[ "${seps[k - 1]-}" != ',' ]] || continue
    n_git=$((n_git + 1))
    j=$((k + 1))
    while ((j < ${#toks[@]})); do
      case "${toks[j]}" in
        -C)
          [[ "${toks[j + 1]-;}" != ';' ]] || return 1
          j=$((j + 2))
          ;;
        --no-pager | -P | --no-optional-locks | --literal-pathspecs) j=$((j + 1)) ;;
        *) break ;;
      esac
    done
    sub="${toks[j]-}"
    next="${toks[j + 1]-;}"
    for ((m = j + 1; m < ${#toks[@]}; m++)); do
      if [[ "${toks[m]}" == ';' ]]; then
        case "${seps[m]}" in
          '(' | '{') ((has_launch)) && return 1 ;;
          ',') ;;
          *) break ;;
        esac
        continue
      fi
      [[ "${toks[m],,}" == --output ]] && return 1
      ((has_launch)) && [[ "${toks[m]}" == '$'* ]] && return 1
    done
    case "$sub" in
      status | log | show | diff | rev-parse | ls-files | ls-tree | cat-file | describe | blame | shortlog | for-each-ref | show-ref | merge-base | rev-list | name-rev | count-objects | version | cherry | range-diff | check-ignore | check-attr) ;;
      grep)
        local re_grep_dq=$'^[^;|&}\n]*"[^"]*\\$'
        [[ "$recovered" =~ [\'\"]${PS_GREP_PAGER_RE#^} ]] && return 1
        gscan="$lc"
        while [[ "$gscan" == *grep* ]]; do
          gscan="${gscan#*grep}"
          [[ "$gscan" =~ $re_grep_dq ]] && return 1
        done
        for ((j = j + 1; j < ${#toks[@]}; j++)); do
          if [[ "${toks[j]}" == ';' ]]; then
            case "${seps[j]}" in
              '(' | '{' | ',') return 1 ;;
              '&') [[ "${toks[j - 1]}" == *'>' ]] || break ;;
              *) break ;;
            esac
          fi
          [[ "${toks[j]}" == *'$'* || "${toks[j]}" =~ $PS_GREP_PAGER_RE ]] && return 1
        done
        ;;
      remote)
        case "$next" in
          ';' | show | get-url) ;;
          -v | --verbose) [[ "${toks[j + 2]-;}" == ';' ]] || return 1 ;;
          *) return 1 ;;
        esac
        ;;
      stash)
        case "$next" in
          list | show) ;;
          *) return 1 ;;
        esac
        ;;
      *) return 1 ;;
    esac
  done
  ((n_git == n_probe))
}
