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
RDT_NM_PY_RUN='(system|popen|getoutput|getstatusoutput|run|call|check_call|check_output|Popen|exec|eval|compile|(posix_)?spawn[lv]?p?e?|exec[lv]p?e?)'
RDT_NM_JS_RUN='(exec|execSync|spawn|spawnSync|execFile|execFileSync|eval|Function)'
RDT_NM_PY_ANY='(^|[^A-Za-z0-9_])((shell|input)[[:space:]]*=[[:space:]]*[^F=[:space:]]|(communicate|pty|asyncio|getattr|importlib|__import__|__dict__|builtins|modules|_getframe|_?operator|attrgetter|methodcaller|ctypes)([^A-Za-z0-9_]|$))'
RDT_NM_JS_ANY=$'(^|[^A-Za-z0-9_$])(shell[[:space:]]*:[[:space:]]*[^f[:space:]]|(constructor|vm|mainModule|binding|global|globalThis|Reflect|createRequire|runIn[A-Za-z]+)([^A-Za-z0-9_$]|$)|import[[:space:]]*\\(|require[[:space:]]*([^([:space:]]|\\([^)]*\\+))|\\\\u|module[.]require|\\[[[:space:]]*\001s[0-9]+\002[[:space:]]*\\+'
RDT_NM_DECL=$'(^|[\n;])[[:space:]]*(def|(import|from|(const|let|var)[^=\n;]*=[[:space:]]*require)[^A-Za-z0-9_][^\n;]*)'
RDT_NM_AS=$'import[^\n;]*[^A-Za-z0-9_](system|popen|run|call|Popen|check_[a-z]+|exec[A-Za-z]*|spawn[A-Za-z]*)([[:space:]]+as[[:space:]]|[[:space:]]*:)'

RDT_NM_FEED='((^|[^A-Za-z0-9_])(input[[:space:]]*=|(communicate|execvp?e?|execlp?e?|(posix_)?spawn[a-z]*|create_subprocess_[a-z]+)[[:space:]]*\())(.*)$'

# shellcheck disable=SC2034,SC2154 # false-positive: rdt_ix_soft is read by rdt_block and rdt_scan_body; ix_v belongs to rdt_ix_code
rdt_ix_strings() {
  local k t="$ix_m" rdt_ix_soft=1 lead=$'^([[:space:],[b]|\001s([0-9]+)\002)'
  [[ "$1" == 1 ]] || rdt_ix_starts_shell || return 0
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

# shellcheck disable=SC2154 # false-positive: lang and ix_v belong to rdt_ix_code
rdt_ix_starts_shell() {
  local t="$ix_m" k run any shell='^(/usr)?(/bin/)?(bash|sh|zsh|dash|ksh)$'
  case "$lang" in
    py) run="$RDT_NM_PY_RUN" any="$RDT_NM_PY_ANY" ;;
    js) run="$RDT_NM_JS_RUN" any="$RDT_NM_JS_ANY" ;;
    *) return 1 ;;
  esac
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
  local options="${RDT_IX_ARGS[1]:-}"
  [[ "$lang" == js && (-z "$options" || ("$options" == '{'*'}' && "$options" != *ecursive* && "$options" != *...* && "$options" != *$'\001'* && "$options" != *'['* && "$options" != *\\*)) ]]
}

rdt_ix_value() {
  local e="$1" v="" part op
  local -i depth=$(($2 + 1))
  local name='^[A-Za-z_][A-Za-z0-9_]*$' hole='\$\{([A-Za-z_][A-Za-z0-9_]*)\}'
  local new='^((tempfile\.)?mkdtemp|([a-z]+\.)?mkdtempSync)[[:space:]]*\([^;]*\)$'
  local same='^((pathlib\.)?Path|str)\(([^()]*)\)$' join='^((os\.)?path\.)?join\((.*)\)$'
  local plus='^(.*[^[:space:]])[[:space:]]*([+/])([^][+/()]+)$'
  local -a RDT_IX_ARGS=()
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
  elif [[ "$e" =~ $new ]] && rdt_ix_one_call "$e"; then
    v=/tmp/new-temp-folder
  elif [[ "$e" =~ $same ]]; then
    rdt_ix_value "${BASH_REMATCH[3]}" "$depth"
    return
  elif rdt_ix_one_call "$e" && [[ "$e" =~ $join ]]; then
    rdt_ix_split "${BASH_REMATCH[3]}" 0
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

rdt_ix_bound() {
  local raw_line line v="" is="$RDT_NM_HEAD${1}$RDT_NM_TAIL" set word op list
  local -i check_cont=0
  local js_cont='^[[:space:]]*([+.?[(:,]|(\|\||&&))'
  set="^[[:space:]]*((const|let|var)[[:space:]]+)?${1}[[:space:]]*=[[:space:]]*([^=>[:space:]].*)\$"
  word="(^|[^A-Za-z0-9_])(for|as|def|class|function|lambda|global|nonlocal|catch|import|with|del|globals|vars|eval|exec)[^A-Za-z0-9_](.*[^A-Za-z0-9_\$.])?${1}$RDT_NM_TAIL"
  op="$RDT_NM_HEAD${1}[[:space:]]*(:[^=]*|[-+*/|&^%@?:<>]+)?=([^=]|\$)"
  list="^[[:space:]]*[(]?([^(=]*[^A-Za-z0-9_\$.(=])?${1}[[:space:]]*[],)}][^(=]*=([^=]|\$)|$RDT_NM_HEAD${1}${RDT_NM_TAIL}[^=]*=>|^[[:space:]]*${1}[[:space:]]*,?[[:space:]]*\$"
  while IFS= read -r raw_line; do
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
      if [[ "$line" =~ $is ]]; then
        if [[ -z "$v" && "$line" =~ $set ]]; then
          v="${BASH_REMATCH[3]}"
          [[ "$v" != *=* || "$v" == *mkdtemp* ]] || return 1
          [[ "$lang" != js || "$has_semi" == 1 ]] || check_cont=1
        elif [[ "$line" =~ $word || "$line" =~ $op || "$line" =~ $list ]]; then
          return 1
        fi
      fi
      ((has_semi)) || break
    done
  done <<<"$ix_m"
  [[ -n "$v" ]] || return 1
  RDT_IX_VAL="$v"
}
