# shellcheck shell=bash

[[ -n "${_RDT_MOD_INTERP_NAMES_LOADED:-}" ]] && return 0
_RDT_MOD_INTERP_NAMES_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

RDT_NM_HEAD='(^|[^A-Za-z0-9_$.])'
RDT_NM_TAIL='([^A-Za-z0-9_$]|$)'
RDT_NM_LITERAL=$'[[:space:]]*\\([[:space:]]*(\\[[[:space:]]*)?\001s[0-9]+\002[[:space:]]*[],)]'
RDT_NM_PY_RUN='(system|popen|getoutput|getstatusoutput|run|call|check_call|check_output|Popen)'
RDT_NM_JS_RUN='(exec|execSync|spawn|spawnSync|execFile|execFileSync)'
RDT_NM_PY_ANY='(^|[^A-Za-z0-9_])((shell|input)[[:space:]]*=[[:space:]]*[^F=[:space:]]|(communicate|pty|asyncio|getattr|importlib|__import__|__dict__|builtins|modules|_getframe|_?operator|attrgetter|methodcaller|ctypes)([^A-Za-z0-9_]|$)|((posix_)?spawn[lv]?p?e?|exec[lv]p?e?)[[:space:]]*\()|(^|[^A-Za-z0-9_$.])(exec|eval|compile)[[:space:]]*\('
RDT_NM_JS_ANY=$'(^|[^A-Za-z0-9_$])(shell[[:space:]]*:[[:space:]]*[^f[:space:]]|(constructor|vm|mainModule|binding|global|globalThis|Reflect|createRequire|runIn[A-Za-z]+)([^A-Za-z0-9_$]|$)|import[[:space:]]*\\(|require[[:space:]]*([^([:space:]]|\\([^)]*\\+))|(^|[^A-Za-z0-9_$.])(eval|Function)[[:space:]]*\\(|\\\\u|module[.]require|\\][[:space:]]*\\(|\\[[[:space:]]*\001s[0-9]+\002[[:space:]]*\\+'
RDT_NM_DECL=$'(^|[\n;])[[:space:]]*(def|(import|from)[^A-Za-z0-9_][^\n;]*|(const|let|var)[^=\n;]*=[[:space:]]*require[[:space:]]*\\([^)\n;]*\\))'
RDT_NM_AS='import[^;]*[^A-Za-z0-9_$](system|popen|run|call|Popen|check_[a-z]+|getoutput|getstatusoutput|exec[A-Za-z]*|spawn[A-Za-z]*|rmSync|rmdirSync|rmtree)([[:space:]]+as[[:space:]]|[[:space:]]*:)|(const|let|var)[[:space:]]*\{[^};]*[^A-Za-z0-9_$](exec[A-Za-z]*|spawn[A-Za-z]*|rmSync|rmdirSync)[[:space:]]*:[[:space:]]*[A-Za-z_$]'

RDT_NM_FEED='((^|[^A-Za-z0-9_])(input[[:space:]]*=|(communicate|execvp?e?|execlp?e?|(posix_)?spawn[a-z]*|create_subprocess_[a-z]+)[[:space:]]*\())(.*)$'

# shellcheck disable=SC2034,SC2154 # false-positive: rdt_ix_soft is read by rdt_block and rdt_scan_body; ix_v and ix_k belong to rdt_ix_code
rdt_ix_strings() {
  local k t="$ix_m" rdt_ix_soft=1 lead=$'^([[:space:],[b]|\001s([0-9]+)\002)' interp_re="" interp_hard=""
  local -i i
  case "$lang" in
    js)
      interp_re='(^|[^A-Za-z0-9_$])(execSync|spawn|spawnSync|execFile|execFileSync|eval|Function|rmSync|rmdirSync|unlink|unlinkSync|Reflect|Proxy|constructor|globalThis|window|vm|createRequire|runIn[A-Za-z]+|mainModule)[[:space:]]*[(.]|(^|[^A-Za-z0-9_$.])exec[[:space:]]*\(|(^|[^A-Za-z0-9_$])(child_process|cp)[[:space:]]*\.[[:space:]]*exec[[:space:]]*\(|\.[[:space:]]*(rm|rmdir)[[:space:]]*\(|\][[:space:]]*\('
      interp_hard='(^|[^A-Za-z0-9_$])(eval|Function|unlink|unlinkSync|Reflect|Proxy|constructor|globalThis|window|vm|createRequire|runIn[A-Za-z]+|mainModule)[[:space:]]*[(.]|\][[:space:]]*\('
      ;;
    py)
      interp_re='(^|[^A-Za-z0-9_])(rmtree|Popen|getoutput|getstatusoutput|(posix_)?spawn[a-z]*|exec[lv][a-z]*|getattr|importlib|__dict__|builtins|globals|locals|vars|methodcaller|attrgetter|ctypes|pty|asyncio|create_subprocess_[a-z]*)[[:space:]]*[(.]|(^|[^A-Za-z0-9_])os[[:space:]]*\.[[:space:]]*(unlink|rmdir|removedirs|remove|system|popen)[[:space:]]*\(|(^|[^A-Za-z0-9_])subprocess[[:space:]]*\.[[:space:]]*(run|call|check_call|check_output|Popen|getoutput|getstatusoutput)[[:space:]]*\(|(^|[^A-Za-z0-9_.])(unlink|rmdir|removedirs|system|popen|exec|eval|compile|__import__)[[:space:]]*\('
      interp_hard='(^|[^A-Za-z0-9_])((posix_)?spawn[a-z]*|exec[lv][a-z]*|getattr|importlib|__dict__|builtins|globals|locals|vars|methodcaller|attrgetter|ctypes|pty|asyncio|create_subprocess_[a-z]*)[[:space:]]*[(.]|(^|[^A-Za-z0-9_])os[[:space:]]*\.[[:space:]]*(unlink|rmdir|removedirs|remove)[[:space:]]*\(|(^|[^A-Za-z0-9_.])(unlink|rmdir|removedirs|exec|eval|compile|__import__)[[:space:]]*\('
      ;;
    *) ;;
  esac
  if [[ -n "$interp_re" ]]; then
    for ((i = 0; i < ${#ix_v[@]}; i++)); do
      [[ ("${ix_k[i]}" == x || "${ix_k[i]}" == u) && "${ix_v[i]}" == *'${'* ]] || continue
      rdt_ix_interp_holes "${ix_v[i]}" "$interp_re" "$interp_hard"
    done
  fi
  [[ "$1" == 1 ]] || rdt_ix_starts_shell || return 0
  local eval_re='(^|[^A-Za-z0-9_$.])(exec|eval|compile|Function)[[:space:]]*\('
  local -i rdt_ix_hole_depth=$((${rdt_ix_hole_depth:-0} + 1))
  if [[ "$ix_m" =~ $eval_re ]]; then
    ((rdt_ix_hole_depth <= 4)) || rdt_block "interp-unplaceable" "deeply nested eval or exec call"
    rdt_ix_soft=0
    for k in ${ix_v[@]+"${ix_v[@]}"}; do
      rdt_ix_code "$lang" "$k" 0 1
    done
  fi
  for k in ${ix_v[@]+"${ix_v[@]}"}; do
    [[ "$k" == *'`'* || "$k" == *'$('* ]] || continue
    rdt_names_deleter "${k,,}" || continue
    ! hook::bash_parse_segments_shfmt "$k" : 1 || rdt_scan_substitutions "$k"
  done
  while [[ "$t" =~ $RDT_NM_FEED ]]; do
    t="${BASH_REMATCH[6]}"
    while [[ "$t" =~ $lead ]]; do
      t="${t:${#BASH_REMATCH[0]}}"
      [[ -z "${BASH_REMATCH[2]}" ]] || rdt_text_scan "${ix_v[BASH_REMATCH[2]]}" 1 only
    done
  done
}

rdt_ix_interp_holes() {
  local s="$1" re="$2" hard="$3" rest="" expr="" ch q="" br='[{}'"'"'"\\]'
  # shellcheck disable=SC2034 # false-positive: rdt_ix_soft is read by rdt_block
  local -i d=0 rdt_ix_soft=0 rdt_ix_hole_depth=$((${rdt_ix_hole_depth:-0} + 1))
  ((rdt_ix_hole_depth <= 4)) || rdt_block "interp-unplaceable" "deeply nested interpolated string"
  while [[ "$s" == *'${'* ]]; do
    s="${s#*'${'}"
    expr=""
    d=1
    q=""
    while [[ -n "$s" && "$d" -gt 0 ]]; do
      # shellcheck disable=SC2295 # false-positive: $br is an intentional glob pattern stored in a variable to avoid '}' closing ${...}
      rest="${s%%$br*}"
      expr+="$rest"
      s="${s:${#rest}}"
      [[ -n "$s" ]] || break
      ch="${s:0:1}"
      s="${s:1}"
      if [[ "$ch" == "\\" && -n "$q" ]]; then
        expr+="$ch${s:0:1}"
        s="${s:1}"
      elif [[ -n "$q" ]]; then
        [[ "$ch" != "$q" ]] || q=""
        expr+="$ch"
      elif [[ "$ch" == "'" || "$ch" == '"' ]]; then
        q="$ch"
        expr+="$ch"
      elif [[ "$ch" == '{' ]]; then
        d=$((d + 1))
        expr+="$ch"
      elif [[ "$ch" == '}' ]]; then
        d=$((d - 1))
        ((d > 0)) && expr+="$ch"
      else
        expr+="$ch"
      fi
    done
    if [[ "$expr" =~ $re ]]; then
      if [[ -n "$hard" && "$expr" =~ $hard ]]; then
        rdt_block "interp-unplaceable" "a delete or shell call inside an interpolated string"
      else
        rdt_ix_code "$lang" "$expr" 0 1
      fi
    fi
  done
}

# shellcheck disable=SC2154 # false-positive: lang and ix_v belong to rdt_ix_code
rdt_ix_starts_shell() {
  local t="$ix_m" k run any shell='^(/usr)?(/bin/)?(bash|sh|zsh|dash|ksh|mksh|ash|yash|csh|tcsh|rbash|fish)$'
  case "$lang" in
    py) run="$RDT_NM_PY_RUN" any="$RDT_NM_PY_ANY" ;;
    js) run="$RDT_NM_JS_RUN" any="$RDT_NM_JS_ANY" ;;
    *) return 1 ;;
  esac
  [[ "$lang" != py ]] || hook::_c_locale rdt_ix_ascii_only "$t" || return 0
  [[ ! "$t" =~ $any && ! "$t" =~ $RDT_NM_AS ]] || return 0
  for k in ${ix_v[@]+"${ix_v[@]}"}; do
    [[ ! "$k" =~ $shell ]] || return 0
  done
  t="${t//re.compile(/}"
  any="(^|[^A-Za-z0-9_\$])$run$RDT_NM_LITERAL"
  while [[ "$t" =~ $any ]]; do
    rdt_deadline
    t="${t/"${BASH_REMATCH[0]}"/ }"
  done
  while [[ "$t" =~ $RDT_NM_DECL ]]; do t="${t/"${BASH_REMATCH[0]}"/}"; done
  any="(^|[^A-Za-z0-9_\$])$run([^A-Za-z0-9_\$]|\$)"
  [[ "$t" =~ $any ]]
}

rdt_ix_one_entry() {
  local a options="${RDT_IX_ARGS[1]:-}"
  for a in ${RDT_IX_ARGS[@]+"${RDT_IX_ARGS[@]}"}; do
    [[ "$a" != ...* ]] || return 1
  done
  [[ "$lang" == js && (-z "$options" || ("$options" == '{'*'}' && "$options" != *ecursive* && "$options" != *...* && "$options" != *$'\001'* && "$options" != *'['* && "$options" != *\\*)) ]]
}

rdt_ix_value() {
  local e="$1" v="" part op a dir=""
  local -i depth=$(($2 + 1))
  local name='^[A-Za-z_][A-Za-z0-9_]*$' hole='\$\{([A-Za-z_][A-Za-z0-9_]*)\}'
  local tmp='^((os|tempfile)\.)?(tmpdir|gettempdir)[[:space:]]*\([[:space:]]*\)$'
  local py_new='^(tempfile\.)?mkdtemp[[:space:]]*\((.*)\)$'
  local js_new='^([A-Za-z_][A-Za-z0-9_]*\.)?mkdtempSync[[:space:]]*\((.*)\)$'
  local kw_ps='^(prefix|suffix)[[:space:]]*=(.*)$' kw_dir='^dir[[:space:]]*=(.*)$'
  local same='^((pathlib\.)?Path|str)\(([^()]*)\)$' join='^((os\.)?path\.)?join\((.*)\)$'
  local plus='^(.*[^[:space:]])[[:space:]]*([+/])([^][+/()]+)$'
  local -a RDT_IX_ARGS=() args=()
  ((depth < 8)) || return 1
  e="${e#"${e%%[![:space:]]*}"}"
  e="${e%"${e##*[![:space:]]}"}"
  if [[ "$e" =~ $RDT_IX_PH_RE ]]; then
    v="${ix_v[BASH_REMATCH[2]]}"
    case "${BASH_REMATCH[1]}" in
      s) ;;
      x)
        while [[ "$v" =~ $hole ]]; do
          rdt_deadline
          part="${BASH_REMATCH[0]}"
          rdt_ix_value "${BASH_REMATCH[1]}" "$depth" || return 1
          [[ "$RDT_IX_VAL" != *'$'* ]] || return 1
          v="${v//"$part"/"$RDT_IX_VAL"}"
        done
        [[ "$v" != *'$'* ]] || return 1
        ;;
      *) return 1 ;;
    esac
  elif [[ "$e" =~ $name ]]; then
    rdt_ix_bound "$e" || return 1
    rdt_ix_value "$RDT_IX_VAL" "$depth"
    return
  elif [[ "$e" =~ $tmp ]]; then
    part="${BASH_REMATCH[3]}"
    op="${BASH_REMATCH[2]:-}"
    rdt_ix_helper_safe ${op:+"$op"} "$part" || return 1
    v=/tmp
  elif rdt_ix_one_call "$e" && [[ "$e" =~ $py_new ]]; then
    part="${BASH_REMATCH[2]}"
    op="${BASH_REMATCH[1]:-}"
    rdt_ix_helper_safe ${op:+tempfile} mkdtemp || return 1
    rdt_ix_split "$part" 0
    args=(${RDT_IX_ARGS[@]+"${RDT_IX_ARGS[@]}"})
    dir=/tmp
    for a in ${args[@]+"${args[@]}"}; do
      if [[ "$a" =~ $kw_ps ]]; then
        rdt_ix_value "${BASH_REMATCH[2]}" "$depth" || return 1
        [[ "$RDT_IX_VAL" != */* && "$RDT_IX_VAL" != *\\* ]] || return 1
      elif [[ "$a" =~ $kw_dir ]]; then
        rdt_ix_value "${BASH_REMATCH[1]}" "$depth" || return 1
        dir="$RDT_IX_VAL"
      else
        return 1
      fi
    done
    rdt_ix_beside_to v "$dir" "new-temp-folder"
  elif rdt_ix_one_call "$e" && [[ "$e" =~ $js_new ]]; then
    part="${BASH_REMATCH[2]}"
    op="${BASH_REMATCH[1]%.}"
    rdt_ix_helper_safe ${op:+"$op"} mkdtempSync || return 1
    rdt_ix_split "$part" 0
    ((${#RDT_IX_ARGS[@]} >= 1)) || return 1
    rdt_ix_value "${RDT_IX_ARGS[0]}" "$depth" || return 1
    v="${RDT_IX_VAL}new-temp-folder"
  elif [[ "$e" =~ $same ]]; then
    part="${BASH_REMATCH[3]}"
    op="${BASH_REMATCH[2]:-}"
    a="${BASH_REMATCH[1]##*.}"
    rdt_ix_helper_safe ${op:+pathlib} "$a" || return 1
    rdt_ix_value "$part" "$depth"
    return
  elif rdt_ix_one_call "$e" && [[ "$e" =~ $join ]]; then
    part="${BASH_REMATCH[3]}"
    op="${BASH_REMATCH[2]:-}"
    a="${BASH_REMATCH[1]:-}"
    rdt_ix_helper_safe ${op:+os} ${a:+path} join || return 1
    rdt_ix_split "$part" 0
    for part in ${RDT_IX_ARGS[@]+"${RDT_IX_ARGS[@]}"}; do
      rdt_ix_value "$part" "$depth" || return 1
      rdt_ix_beside_to v "$v" "$RDT_IX_VAL"
    done
  elif [[ "$e" =~ $plus ]]; then
    e="${BASH_REMATCH[1]}"
    op="${BASH_REMATCH[2]}"
    rdt_ix_value "${BASH_REMATCH[3]}" "$depth" || return 1
    part="$RDT_IX_VAL"
    rdt_ix_value "$e" "$depth" || return 1
    v="$RDT_IX_VAL"
    if [[ "$op" == + ]]; then v+="$part"; else rdt_ix_beside_to v "$v" "$part"; fi
  else
    return 1
  fi
  RDT_IX_VAL="$v"
}

rdt_ix_one_call() {
  local t="$1" inner='\([^()]*\)' name='^[A-Za-z_][A-Za-z0-9_.]*$'
  while [[ "$t" =~ $inner ]]; do t="${t/"${BASH_REMATCH[0]}"/}"; done
  [[ "$t" =~ $name ]]
}

rdt_ix_beside_to() {
  if [[ -z "$2" || ("$3" == /* && "$lang" == py) ]]; then
    printf -v "$1" '%s' "$3"
  else
    printf -v "$1" '%s/%s' "$2" "$3"
  fi
}

rdt_ix_hole_binds() {
  local s="" code="" v opens closes gap head='(^|[.]{3}|[^A-Za-z0-9_$.])' sep=$'\001' re
  local -i i seen=0 torn=0
  for ((i = 0; i < ${#ix_v[@]}; i++)); do
    v="${ix_v[i]}"
    if [[ ("${ix_k[i]}" == x || "${ix_k[i]}" == u) && "$v" == *'${'* ]]; then
      seen=1
      v="{${v#*'${'}"
      code+="$sep$v"
      opens="${v//[!\{]/}"
      closes="${v//[!\}]/}"
      ((${#opens} == ${#closes})) || torn=1
    elif ((torn)); then
      code+="$sep$v"
    fi
    ((seen == 0)) || s+="$sep$v"
  done
  ((seen)) || return 1
  [[ ! "$code" =~ $2 ]] || return 0
  if [[ "$lang" == py ]]; then
    gap=$'([[:space:]]|\\\\|#[^\n]*\n)*'
    re="$head$1$gap:="
    [[ "$s" =~ $re ]]
    return
  fi
  re='\\u(00[3-7]|[{]0*[3-7][0-9A-Fa-f][}])'
  [[ ! "$code" =~ $re ]] || return 0
  gap=$'([[:space:]]|/[*]([^*]|[*]+[^*/])*[*]+/|//[^\n]*\n)*'
  v="=$gap([^=>\$/[:space:]]|/[^*/]|\\\$([^{]|\$)|\$)"
  re="$head$1$gap([-+*/%&|^]|[*][*]|&&|[|][|]|[?][?]|<<|>>>?)?$v"
  [[ ! "$s" =~ $re ]] || return 0
  re="$head$1([^A-Za-z0-9_\$$sep][^$sep]*)?[]}]$gap$v"
  [[ ! "$s" =~ $re ]] || return 0
  re="(^|[^A-Za-z0-9_\$])for([[:space:]]|await)*[(]([^;$sep]*[^A-Za-z0-9_\$.;$sep])?$1([^A-Za-z0-9_\$;$sep][^;$sep]*)?[^A-Za-z0-9_\$;$sep](of|in)[^A-Za-z0-9_\$]"
  [[ "$s" =~ $re ]]
}

rdt_ix_ascii_only() {
  local re=$'[^[:print:][:space:]\001\002]'
  [[ ! "$1" =~ $re ]]
}

# shellcheck disable=SC2154 # false-positive: lang, ix_cm, ix_v belong to rdt_ix_code
rdt_ix_js_regex_safe() {
  [[ "$lang" == js ]] || return 0
  local is="$RDT_NM_HEAD${1}$RDT_NM_TAIL" dyn="$2" js_with="$3" m="$4" sv
  if [[ -n "${ix_cm-}" && ("$ix_cm" =~ $is || "$ix_cm" =~ $dyn || "$ix_cm" =~ $js_with || "$ix_cm" == *'\u'*) ]]; then
    return 1
  fi
  if [[ "$m" == *'/'* ]]; then
    for sv in ${ix_v[@]+"${ix_v[@]}"}; do
      [[ ! "$sv" =~ $is && ! "$sv" =~ $dyn && ! "$sv" =~ $js_with && "$sv" != *'\u'* ]] || return 1
    done
  fi
  return 0
}

rdt_ix_helper_safe() {
  [[ "$lang" == py || "$lang" == js ]] || return 1
  local _hm="${ix_m//re.compile(/}" bs="\\" h is raw_line rest line req_re imp_re py_imp_re py_bare_imp_re def_re as_re asg_re destr_re end_name lam_re catch_re for_re case_re decl_re js_meth _po _pc _arr _after _phead _pch
  local -i has_semi pend_eq param_depth meth_depth meth_hit meth_brace _pi _pd
  local dyn='(^|[^A-Za-z0-9_$])(exec|eval|compile|globals|locals|vars|setattr|delattr|getattr|_getframe|f_globals|f_locals|f_builtins|__dict__|__builtins__|builtins|__import__|importlib|inspect|ctypes|globalThis|window|Reflect|Proxy|Function)([^A-Za-z0-9_$]|$)|sys\.modules'
  local py_star='(^|[^A-Za-z0-9_])import([[:space:]]|\\)*[*]'
  local js_with='(^|[^A-Za-z0-9_$])(with[[:space:]]*\(|global([^A-Za-z0-9_$]|$))'
  local lead_eq='^[[:space:]]*(:[^=]*|[-+*/|&^%@?:<>]+)?=([^=]|$)'
  local param_start='(^|[^A-Za-z0-9_$.])(def[[:space:]]+[^(]*|function(([[:space:]]+|\*)[^(]*|[[:space:]]*))\('
  local js_arrow_start='(=|,|\(|:|\[|\?|=>|(^|[^A-Za-z0-9_$.])return[[:space:]]+)[[:space:]]*(async[[:space:]]+)?\('
  local js_meth_name=$'(#?[A-Za-z_$][A-Za-z0-9_$]*|[0-9]+(\\.[0-9]+)?|\\[([^][]|\\[[^][]*\\])*\\]|\001[a-z][0-9]+\002)'
  local js_meth_mod='((async|static|public|private|protected|readonly|override|get|set)[[:space:]]+)*\*?'
  local js_meth_open="(^|[{,;])[[:space:]]*${js_meth_mod}${js_meth_name}[[:space:]]*\\("
  local js_meth_close='\)[[:space:]]*\{'
  if [[ "$lang" == py ]]; then
    _hm="${_hm//"$bs"$'\r\n'/ }"
    _hm="${_hm//"$bs"$'\n'/ }"
  fi
  hook::_c_locale rdt_ix_ascii_only "$_hm" || return 1
  [[ ! "$_hm" =~ $dyn ]] || return 1
  [[ "$lang" != js || (! "$_hm" =~ $js_with && "$_hm" != *'\u'*) ]] || return 1
  [[ "$lang" != py || ! "$_hm" =~ $py_star ]] || return 1
  for h in "$@"; do
    ! rdt_ix_hole_binds "$h" "$dyn" || return 1
    rdt_ix_js_regex_safe "$h" "$dyn" "$js_with" "$_hm" || return 1
    is="$RDT_NM_HEAD${h}$RDT_NM_TAIL"
    def_re="(^|[^A-Za-z0-9_\$.])(def|class|function)[[:space:]]+\\*?${h}([^A-Za-z0-9_\$]|$)"
    as_re="(^|[^A-Za-z0-9_\$.])as[[:space:]]+${h}([^A-Za-z0-9_\$]|$)"
    [[ ! "$_hm" =~ $def_re && ! "$_hm" =~ $as_re ]] || return 1
    asg_re="(^|[^A-Za-z0-9_\$])${h}[[:space:]]*(:[^=]*|[-+*/|&^%@?:<>]+)?=([^=]|$)"
    destr_re="^[[:space:]]*[(]?([^(=]*[^A-Za-z0-9_\$.(=])?${h}[[:space:]]*[],)}][^(=]*=([^=]|$)"
    end_name="$RDT_NM_HEAD${h}[[:space:]]*\\\\?[[:space:]]*$"
    lam_re="(^|[^A-Za-z0-9_\$.])lambda([^:]*[^A-Za-z0-9_\$.])?${h}([^A-Za-z0-9_\$][^:]*)?:"
    catch_re="(^|[^A-Za-z0-9_\$.])catch[[:space:]]*\\(([^)]*[^A-Za-z0-9_\$.])?${h}([^A-Za-z0-9_\$][^)]*)?\\)"
    if [[ "$lang" == py ]]; then
      for_re="(^|[^A-Za-z0-9_\$.])for[[:space:]]+([^:]*[^A-Za-z0-9_\$.])?${h}([^A-Za-z0-9_\$][^:]*)?[^A-Za-z0-9_\$]in([^A-Za-z0-9_\$]|$)"
    else
      for_re="(^|[^A-Za-z0-9_\$.])for([[:space:]]|await)*\\(([^;]*[^A-Za-z0-9_\$.])?${h}([^A-Za-z0-9_\$][^;]*)?[^A-Za-z0-9_\$](of|in)([^A-Za-z0-9_\$]|$)"
    fi
    case_re="(^|[^A-Za-z0-9_\$.])case[[:space:]]+([^:]*[^A-Za-z0-9_\$.])?${h}([^A-Za-z0-9_\$][^:]*)?:"
    decl_re="(^|[^A-Za-z0-9_\$.])(del|global|nonlocal)([^=;]*[^A-Za-z0-9_\$.])?${h}([^A-Za-z0-9_\$]|$)"
    js_meth="${js_meth_open}(([^()]|\\([^()]*\\))*[^A-Za-z0-9_\$.])?${h}([^A-Za-z0-9_\$]([^()]|\\([^()]*\\))*)?${js_meth_close}"
    req_re=$'^[[:space:]]*(const|let|var)[[:space:]]+([^=:\n;]*[^A-Za-z0-9_$:])?'"${h}"$'([^A-Za-z0-9_$][^=\n;]*)?=[[:space:]]*require[[:space:]]*\\([[:space:]]*\001s([0-9]+)\002[[:space:]]*\\)[[:space:]]*$'
    imp_re=$'import[^\n;]*([^A-Za-z0-9_$])'"${h}"$'([^A-Za-z0-9_$])[^\n;]*from[[:space:]]*\001s([0-9]+)\002'
    py_imp_re="^[[:space:]]*from[[:space:]]+([A-Za-z0-9_.]+)[[:space:]]+import[[:space:]]+(.*[^A-Za-z0-9_])?${h}([^A-Za-z0-9_]|$)"
    py_bare_imp_re="^[[:space:]]*import[[:space:]]+(.*[^A-Za-z0-9_.])?${h}([^A-Za-z0-9_]|$)"
    pend_eq=0
    param_depth=0
    meth_depth=0
    meth_hit=0
    meth_brace=0
    while IFS= read -r raw_line; do
      if ((meth_brace)) && [[ "$raw_line" == *[![:space:]]* ]]; then
        [[ ! "$raw_line" =~ ^[[:space:]]*\{ ]] || return 1
        meth_brace=0
      fi
      if ((pend_eq)) && [[ "$raw_line" == *[![:space:]]* ]]; then
        [[ ! "$raw_line" =~ $lead_eq ]] || return 1
        pend_eq=0
      fi
      rest="$raw_line"
      while :; do
        if [[ "$rest" == *';'* ]]; then
          line="${rest%%;*}"
          rest="${rest#*;}"
          has_semi=1
        else
          line="$rest"
          rest=""
          has_semi=0
        fi
        if ((meth_depth > 0)); then
          [[ ! "$line" =~ $is ]] || meth_hit=1
          _po="${line//[^(]/}"
          _pc="${line//[^)]/}"
          meth_depth=$((meth_depth + ${#_po} - ${#_pc}))
          if ((meth_depth <= 0)); then
            meth_depth=0
            if ((meth_hit)); then
              [[ ! "$line" =~ $js_meth_close ]] || return 1
              [[ ! "$line" =~ \)[[:space:]]*$ ]] || meth_brace=1
            fi
            meth_hit=0
          fi
        fi
        if ((param_depth > 0)); then
          [[ ! "$line" =~ $is ]] || return 1
          _po="${line//[^(]/}"
          _pc="${line//[^)]/}"
          param_depth=$((param_depth + ${#_po} - ${#_pc}))
          ((param_depth >= 0)) || param_depth=0
        elif [[ "$line" =~ $param_start ]]; then
          _after="${line#*"${BASH_REMATCH[0]}"}"
          _pd=1
          for ((_pi = 0; _pi < ${#_after}; _pi++)); do
            _pch="${_after:_pi:1}"
            if [[ "$_pch" == "(" ]]; then
              ((_pd += 1))
            elif [[ "$_pch" == ")" ]]; then
              ((_pd -= 1))
              ((_pd == 0)) && break
            fi
          done
          _phead="${_after:0:_pi}"
          [[ ! "$_phead" =~ $is ]] || return 1
          ((_pd > 0)) && param_depth="$_pd"
        elif [[ "$lang" == js && "$line" == *'=>'* ]]; then
          _arr="${line%=>*}"
          [[ ! "$_arr" =~ $is ]] || return 1
          _po="${line//[^(]/}"
          _pc="${line//[^)]/}"
          ((${#_po} <= ${#_pc})) || return 1
        elif [[ "$lang" == js && "$_hm" == *'=>'* && "$line" =~ $js_arrow_start ]]; then
          _po="${line//[^(]/}"
          _pc="${line//[^)]/}"
          if ((${#_po} > ${#_pc})); then
            [[ ! "$line" =~ $is ]] || return 1
            param_depth=$((${#_po} - ${#_pc}))
          fi
        elif [[ "$lang" == js && "$meth_depth" == 0 && "$line" =~ $js_meth_open ]]; then
          case "${BASH_REMATCH[4]}" in
            if | while | switch | for) ;;
            *)
              _after="${line#*"${BASH_REMATCH[0]}"}"
              _po="${line//[^(]/}"
              _pc="${line//[^)]/}"
              if ((${#_po} > ${#_pc})); then
                meth_depth=$((${#_po} - ${#_pc}))
                [[ "$_after" =~ $is ]] && meth_hit=1 || meth_hit=0
              elif [[ "$line" =~ \)[[:space:]]*$ && "$_after" =~ $is ]]; then
                meth_brace=1
              fi
              ;;
          esac
        fi
        if [[ "$lang" == py && "$line" =~ $py_imp_re ]]; then
          case "${BASH_REMATCH[1]}" in
            os | os.path | posixpath | ntpath | pathlib | tempfile) ;;
            *) return 1 ;;
          esac
        elif [[ "$lang" == py && "$line" =~ $py_bare_imp_re ]]; then
          case "$h" in
            os | posixpath | ntpath | pathlib | tempfile) ;;
            *) return 1 ;;
          esac
        fi
        if [[ "$lang" == js && "$line" =~ $imp_re ]]; then
          case "${ix_v[BASH_REMATCH[3]]}" in
            fs | node:fs | os | node:os | path | node:path) ;;
            *) return 1 ;;
          esac
        fi
        if [[ "$line" =~ $is ]]; then
          if [[ "$line" =~ $asg_re || "$line" =~ $destr_re ]]; then
            if [[ "$lang" == js && "$line" =~ $req_re ]]; then
              case "${ix_v[BASH_REMATCH[4]]}" in
                fs | node:fs | os | node:os | path | node:path) ;;
                *) return 1 ;;
              esac
            else
              return 1
            fi
          elif [[ "$line" =~ $for_re || "$line" =~ $decl_re ]]; then
            return 1
          elif [[ "$lang" == py && ("$line" =~ $lam_re || "$line" =~ $case_re) ]]; then
            return 1
          elif [[ "$lang" == js && ("$line" =~ $catch_re || ("$line" =~ $js_meth && ! "${BASH_REMATCH[4]}" =~ ^(if|while|switch|for)$)) ]]; then
            return 1
          elif ((has_semi == 0)) && [[ "$line" =~ $end_name ]]; then
            pend_eq=1
          fi
        fi
        ((has_semi)) || break
      done
    done <<<"$_hm"
  done
  return 0
}

rdt_ix_bound() {
  [[ "$lang" == py || "$lang" == js ]] || return 1
  local raw_line line v="" is="$RDT_NM_HEAD${1}$RDT_NM_TAIL" set word op list js_meth js_meth_open js_meth_close end_name bs="\\" _m="${ix_m//re.compile(/}" _po _pc _arr _after
  local -i check_cont=0 pend_eq=0 param_depth=0 meth_depth=0 meth_hit=0 meth_brace=0
  local dyn='(^|[^A-Za-z0-9_$])(exec|eval|compile|globals|locals|vars|setattr|delattr|getattr|_getframe|f_globals|f_locals|f_builtins|__dict__|__builtins__|builtins|__import__|importlib|inspect|ctypes|globalThis|window|Reflect|Proxy|Function)([^A-Za-z0-9_$]|$)|sys\.modules'
  local py_star='(^|[^A-Za-z0-9_])import([[:space:]]|\\)*[*]'
  local js_with='(^|[^A-Za-z0-9_$])(with[[:space:]]*\(|global([^A-Za-z0-9_$]|$))'
  local js_cont='^[[:space:]]*([+.?[(:,]|(\|\||&&))'
  local lead_eq='^[[:space:]]*(:[^=]*|[-+*/|&^%@?:<>]+)?=([^=]|$)'
  local param_start='(^|[^A-Za-z0-9_$.])(def[[:space:]]+[^(]*|function(([[:space:]]+|\*)[^(]*|[[:space:]]*))\('
  local js_arrow_start='(=|,|\(|:|\[|\?|=>|(^|[^A-Za-z0-9_$.])return[[:space:]]+)[[:space:]]*(async[[:space:]]+)?\('
  local js_meth_name=$'(#?[A-Za-z_$][A-Za-z0-9_$]*|[0-9]+(\\.[0-9]+)?|\\[([^][]|\\[[^][]*\\])*\\]|\001[a-z][0-9]+\002)'
  local js_meth_mod='((async|static|public|private|protected|readonly|override|get|set)[[:space:]]+)*\*?'
  js_meth_open="(^|[{,;])[[:space:]]*${js_meth_mod}${js_meth_name}[[:space:]]*\\("
  js_meth_close='\)[[:space:]]*\{'
  if [[ "$lang" == py ]]; then
    _m="${_m//"$bs"$'\r\n'/ }"
    _m="${_m//"$bs"$'\n'/ }"
  fi
  hook::_c_locale rdt_ix_ascii_only "$_m" || return 1
  [[ ! "$_m" =~ $dyn ]] || return 1
  [[ "$lang" != js || (! "$_m" =~ $js_with && "$_m" != *'\u'*) ]] || return 1
  [[ "$lang" != py || ! "$_m" =~ $py_star ]] || return 1
  ! rdt_ix_hole_binds "$1" "$dyn" || return 1
  rdt_ix_js_regex_safe "$1" "$dyn" "$js_with" "$_m" || return 1
  set="^[[:space:]]*((const|let|var)[[:space:]]+)?${1}[[:space:]]*=[[:space:]]*([^=>[:space:]].*)\$"
  word="(^|[^A-Za-z0-9_])(for|as|def|class|function|lambda|global|nonlocal|catch|import|with|del|case|globals|vars|eval|exec)[^A-Za-z0-9_](.*[^A-Za-z0-9_\$.])?${1}$RDT_NM_TAIL"
  op="$RDT_NM_HEAD${1}[[:space:]]*(:[^=]*|[-+*/|&^%@?:<>]+)?=([^=]|\$)"
  list="^[[:space:]]*[(]?([^(=]*[^A-Za-z0-9_\$.(=])?${1}[[:space:]]*[],)}][^(=]*=([^=]|\$)|$RDT_NM_HEAD${1}${RDT_NM_TAIL}[^=]*=>|^[[:space:]]*(\*{1,2}|\.\.\.|[A-Za-z_\$][A-Za-z0-9_\$]*[[:space:]]*:[[:space:]]*)?${1}[[:space:]]*(:[^=]*)?[,)}]?[[:space:]]*:?[[:space:]]*\$"
  js_meth="${js_meth_open}(([^()]|\\([^()]*\\))*[^A-Za-z0-9_\$.])?${1}([^A-Za-z0-9_\$]([^()]|\\([^()]*\\))*)?${js_meth_close}"
  end_name="$RDT_NM_HEAD${1}[[:space:]]*\\\\?[[:space:]]*\$"
  while IFS= read -r raw_line; do
    if ((meth_brace)) && [[ "$raw_line" == *[![:space:]]* ]]; then
      [[ ! "$raw_line" =~ ^[[:space:]]*\{ ]] || return 1
      meth_brace=0
    fi
    if ((pend_eq)) && [[ "$raw_line" == *[![:space:]]* ]]; then
      [[ ! "$raw_line" =~ $lead_eq ]] || return 1
      pend_eq=0
    fi
    if ((check_cont)) && [[ "$raw_line" == *[![:space:]]* ]]; then
      [[ ! "$raw_line" =~ $js_cont ]] || return 1
      check_cont=0
    fi
    local rest="$raw_line" has_semi
    while :; do
      if [[ "$rest" == *';'* ]]; then
        line="${rest%%;*}"
        rest="${rest#*;}"
        has_semi=1
      else
        line="$rest"
        rest=""
        has_semi=0
      fi
      if ((meth_depth > 0)); then
        [[ ! "$line" =~ $is ]] || meth_hit=1
        _po="${line//[^(]/}"
        _pc="${line//[^)]/}"
        meth_depth=$((meth_depth + ${#_po} - ${#_pc}))
        if ((meth_depth <= 0)); then
          meth_depth=0
          if ((meth_hit)); then
            [[ ! "$line" =~ $js_meth_close ]] || return 1
            [[ ! "$line" =~ \)[[:space:]]*$ ]] || meth_brace=1
          fi
          meth_hit=0
        fi
      fi
      if ((param_depth > 0)); then
        [[ ! "$line" =~ $is ]] || return 1
        _po="${line//[^(]/}"
        _pc="${line//[^)]/}"
        param_depth=$((param_depth + ${#_po} - ${#_pc}))
        ((param_depth >= 0)) || param_depth=0
      elif [[ "$line" =~ $param_start ]]; then
        [[ ! "$line" =~ $is ]] || return 1
        _po="${line//[^(]/}"
        _pc="${line//[^)]/}"
        if ((${#_po} > ${#_pc})); then
          param_depth=$((${#_po} - ${#_pc}))
        fi
      elif [[ "$lang" == js && "$line" == *'=>'* ]]; then
        _arr="${line%=>*}"
        [[ ! "$_arr" =~ $is ]] || return 1
        _po="${line//[^(]/}"
        _pc="${line//[^)]/}"
        ((${#_po} <= ${#_pc})) || return 1
      elif [[ "$lang" == js && "$_m" == *'=>'* && "$line" =~ $js_arrow_start ]]; then
        _po="${line//[^(]/}"
        _pc="${line//[^)]/}"
        if ((${#_po} > ${#_pc})); then
          [[ ! "$line" =~ $is ]] || return 1
          param_depth=$((${#_po} - ${#_pc}))
        fi
      elif [[ "$lang" == js && "$meth_depth" == 0 && "$line" =~ $js_meth_open ]]; then
        case "${BASH_REMATCH[4]}" in
          if | while | switch) ;;
          *)
            _after="${line#*"${BASH_REMATCH[0]}"}"
            _po="${line//[^(]/}"
            _pc="${line//[^)]/}"
            if ((${#_po} > ${#_pc})); then
              meth_depth=$((${#_po} - ${#_pc}))
              [[ "$_after" =~ $is ]] && meth_hit=1 || meth_hit=0
            elif [[ "$line" =~ \)[[:space:]]*$ && "$_after" =~ $is ]]; then
              meth_brace=1
            fi
            ;;
        esac
      fi
      if [[ "$line" =~ $is ]]; then
        if [[ -z "$v" && "$line" =~ $set ]]; then
          v="${BASH_REMATCH[3]}"
          [[ "$v" != *=* || "$v" == *mkdtemp* ]] || return 1
          [[ "$lang" != js || "$has_semi" == 1 ]] || check_cont=1
        elif [[ "$line" =~ $word || "$line" =~ $op || "$line" =~ $list ]]; then
          return 1
        elif [[ "$lang" == js && "$line" =~ $js_meth && ! "${BASH_REMATCH[4]}" =~ ^(if|while|switch)$ ]]; then
          return 1
        elif ((has_semi == 0)) && [[ "$line" =~ $end_name ]]; then
          pend_eq=1
        fi
      fi
      ((has_semi)) || break
    done
  done <<<"$_m"
  [[ -n "$v" ]] || return 1
  RDT_IX_VAL="$v"
}
