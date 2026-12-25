# shellcheck shell=bash

[[ -n "${_RDT_MOD_INTERP_EVAL_LOADED:-}" ]] && return 0
_RDT_MOD_INTERP_EVAL_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70
: "${rdt_ix_soft:=0}" "${RDT_IX_VAL:=}"

rdt_ix_code() {
  local lang="$1" ix_m="" ix_cm="" ix_ri k rdt_ix_strict="${4:-0}"
  local -a ix_v=() ix_k=() ix_re=()
  if [[ "$rdt_ix_strict" == 0 ]]; then
    case "${2,,}" in
      *rm* | *-delete* | *.delete* | *unlink* | *rsync* | *robocopy* | *worktree* | *remove* | *mv* | *truncate* | \
        *shred* | *of=* | *base64* | *base32* | *basenc* | *xxd* | *cmd*rd*) ;;
      *) return 0 ;;
    esac
  fi
  hook::_c_locale rdt_ix_lex "$2"
  if [[ "$lang" == js ]]; then
    local _cm_re=$'([]A-Za-z0-9_$)])[[:space:]]*\\[[[:space:]]*\001s([0-9]+)\002[[:space:]]*\\]' _cm_v
    while [[ "$ix_m" =~ $_cm_re ]]; do
      rdt_deadline
      _cm_v="${ix_v[BASH_REMATCH[2]]-}"
      case "$_cm_v" in
        rmSync | rmdirSync | rm | rmdir | exec | execSync | spawn | spawnSync | execFile | execFileSync)
          ix_m="${ix_m/"${BASH_REMATCH[0]}"/"${BASH_REMATCH[1]}.${_cm_v}"}"
          ;;
        *)
          ix_m="${ix_m/"${BASH_REMATCH[0]}"/"${BASH_REMATCH[1]}["$'\001'"k${BASH_REMATCH[2]}"$'\002'"]"}"
          ;;
      esac
    done
    ix_m="${ix_m//$'\001k'/$'\001s'}"
  fi
  case "$lang" in
    py)
      ix_re=(del '(^|[^A-Za-z0-9_])(rmtree)'
        run '(^|[^A-Za-z0-9_])(system|popen|run|call|check_call|check_output|Popen|getoutput|getstatusoutput)')
      ;;
    js)
      ix_re=(del '(^|[^A-Za-z0-9_$])(rmSync|rmdirSync)'
        del '(\.)(rm|rmdir)'
        run '(^|[^A-Za-z0-9_$])(exec|execSync|spawn|spawnSync|execFile|execFileSync)')
      ;;
    rb)
      ix_re=(del '(^|[^A-Za-z0-9_])((FileUtils\.)?(rm_rf|rm_r|rmtree|remove_dir|remove_entry|remove_entry_secure)|FileUtils\.(rm|rm_f|remove|rmdir|remove_file|safe_unlink)|(File|Dir)\.(delete|unlink|rmdir))'
        run '(^|[^A-Za-z0-9_])(system|exec|spawn|popen|popen2|popen2e|popen3|capture2|capture2e|capture3)')
      ;;
    *)
      ix_re=(del '(^|[^A-Za-z0-9_$@%>])(rmtree|remove_tree|unlink|rmdir)'
        run '(^|[^A-Za-z0-9_$@%>])(system|exec)')
      ;;
  esac
  for ((ix_ri = 0; ix_ri < ${#ix_re[@]}; ix_ri += 2)); do
    rdt_ix_calls "${ix_re[ix_ri]}" "${ix_re[ix_ri + 1]}"
  done
  rdt_ix_strings "${3:-}"
  if [[ -n "$ix_cm" ]]; then
    for ((ix_ri = 1; ix_ri < ${#ix_re[@]}; ix_ri += 2)); do
      if [[ "$ix_cm" =~ ${ix_re[ix_ri]} ]]; then
        rdt_ix_unplaceable "${BASH_REMATCH[2]}" "a call after a comment character that may sit in a regex literal, to"
        break
      fi
    done
    case "$lang" in
      rb) ix_ri='(`)|(%x)([^A-Za-z0-9]|$)' ;;
      pl) ix_ri='(`)|(^|[^A-Za-z0-9_$@%>])(qx)([^A-Za-z0-9_]|$)' ;;
      *) ix_ri="" ;;
    esac
    if [[ -n "$ix_ri" && "$ix_cm" =~ $ix_ri ]]; then
      if [[ -n "${BASH_REMATCH[1]}" ]]; then
        ix_ri='`'
      elif [[ "$lang" == rb ]]; then
        ix_ri='%x'
      else
        ix_ri='qx'
      fi
      rdt_ix_unplaceable "$ix_ri" "a shell command after a comment character that may sit in a regex literal, run by"
    fi
  fi
  for ((k = 0; k < ${#ix_k[@]}; k++)); do
    case "${ix_k[k]}" in
      c) rdt_ix_shell "${ix_v[k]}" ;;
      d) rdt_ix_unplaceable $'\001'"d$k"$'\002' "the command given as" ;;
      *) ;;
    esac
  done
  return 0
}

rdt_ix_calls() {
  local re="$2" m="$ix_m" name t pl imp
  local re_open='^[[:space:]]*\(' re_bare='^[[:blank:]]+[^][:space:]=,.;)}|&?+*/<>!~{-]'
  local re_end=$'^[[:blank:]]*([;}\n]|$)'
  while [[ "$m" =~ $re ]]; do
    rdt_deadline
    name="${BASH_REMATCH[2]}"
    m="${m#*"${BASH_REMATCH[0]}"}"
    imp=0
    [[ "$lang:$1:$name" == pl:del:unlink || "$lang:$1:$name" == pl:del:rmdir ]] && imp=1
    if [[ "$m" =~ $re_open ]]; then
      t="${m#*"("}"
      pl=0
    elif [[ "$lang" == rb || "$lang" == pl ]] && [[ "$m" =~ $re_bare ]]; then
      t="$m"
      pl=1
    elif ((imp)) && [[ "$m" =~ $re_end ]]; then
      t=""
      pl=1
    else
      continue
    fi
    rdt_ix_split "$t" "$pl"
    if ((imp && ${#RDT_IX_ARGS[@]} == 0)); then
      rdt_ix_unplaceable '$_'
    elif [[ "$1" == del ]] && rdt_ix_one_entry; then
      :
    elif [[ "$1" == del ]]; then
      rdt_ix_del ${RDT_IX_ARGS[@]+"${RDT_IX_ARGS[@]}"}
    else
      rdt_ix_run "$name" ${RDT_IX_ARGS[@]+"${RDT_IX_ARGS[@]}"}
    fi
  done
  return 0
}

rdt_ix_split() {
  local r="$1" pl="$2" d=0 argbuf="" ch re a kw
  local -a pieces=()
  if ((pl)); then re=$'^([^][(){},;\n]*)([][(){},;\n])'; else re='^([^][(){},]*)([][(){},])'; fi
  while [[ "$r" =~ $re ]]; do
    argbuf+="${BASH_REMATCH[1]}"
    ch="${BASH_REMATCH[2]}"
    r="${r:${#BASH_REMATCH[0]}}"
    case "$ch" in
      '(' | '[' | '{')
        d=$((d + 1))
        argbuf+="$ch"
        ;;
      ',')
        if ((d)); then
          argbuf+="$ch"
        else
          pieces+=("$argbuf")
          argbuf=""
        fi
        ;;
      *)
        if ((d == 0)); then
          r=""
          break
        fi
        if [[ "$ch" != ';' && "$ch" != $'\n' ]]; then d=$((d - 1)); fi
        argbuf+="$ch"
        ;;
    esac
  done
  pieces+=("$argbuf$r")
  RDT_IX_ARGS=()
  for a in "${pieces[@]}"; do
    a="${a#"${a%%[![:space:]]*}"}"
    if ((pl)); then
      a="${a%%&&*}"
      a="${a%%||*}"
      for kw in 'if' 'unless' 'or' 'and' 'while' 'until' 'for' 'foreach' 'do'; do
        [[ "$a" == "$kw" || "$a" == "$kw"[[:blank:]]* ]] && a=""
        a="${a%%[[:blank:]]"$kw"[[:blank:]]*}"
        a="${a%[[:blank:]]"$kw"}"
      done
    fi
    a="${a%"${a##*[![:space:]]}"}"
    [[ -n "$a" ]] && RDT_IX_ARGS+=("$a")
  done
  return 0
}

rdt_ix_del() {
  local a k=0
  for a in "$@"; do
    k=$((k + 1))
    case "$lang" in
      py | js) ((k > 1)) && break ;;
      rb) [[ "$a" =~ $RDT_IX_KWARG_RE ]] && continue ;;
      *)
        [[ "$a" =~ ^[0-9]+$ ]] && continue
        ((k == $#)) && [[ "$a" == '{'*'}' || "$a" =~ ^\\%[A-Za-z_][A-Za-z0-9_]*$ ]] && continue
        ;;
    esac
    rdt_ix_target "$a"
  done
  return 0
}

rdt_ix_target() {
  local e
  local -a el=("$1")
  if [[ "$1" == '['*']' ]]; then
    rdt_ix_split "${1:1:${#1}-2}" 0
    el=(${RDT_IX_ARGS[@]+"${RDT_IX_ARGS[@]}"})
  fi
  for e in ${el[@]+"${el[@]}"}; do
    if rdt_ix_value "$e" 0; then
      rdt_ix_path "$RDT_IX_VAL"
    else
      rdt_ix_unplaceable "$e"
    fi
  done
  return 0
}

rdt_ix_path() {
  local v="$1" h
  case "$v" in
    *'$'* | *'`'*)
      h="${v#\$HOME}"
      [[ "$h" == "$v" ]] && h="${v#\$\{HOME\}}"
      if [[ "$h" != "$v" && (-z "$h" || "$h" == /*) && "$h" != *[\$\`]* ]]; then
        rdt_delete_operand "$v" 2
      else
        rdt_ix_unplaceable "'$v'"
      fi
      ;;
    *) rdt_delete_operand "$v" 3 ;;
  esac
}

rdt_ix_unplaceable() {
  ((rdt_ix_soft == 0)) || return 0
  local s="$1" what="${2:-the path given as}" apos="'"
  while [[ "$s" =~ $RDT_IX_PH_ANY ]]; do
    s="${s/"${BASH_REMATCH[0]}"/"$apos${ix_v[BASH_REMATCH[2]]}$apos"}"
  done
  ((${#s} > 120)) && s="${s:0:120}..."
  rdt_block "interp-unplaceable" "$what $s"
}

rdt_ix_run() {
  local name="$1" a w rc
  shift
  local -a ra=() argv=()
  for a in "$@"; do
    if [[ "$lang" == rb ]]; then
      [[ "$a" == '{'*'}' && ${#ra[@]} -eq 0 ]] && continue
      [[ "$a" =~ $RDT_IX_KWARG_RE ]] && continue
    fi
    ra+=("$a")
  done
  ((${#ra[@]})) || return 0
  case "$lang:$name" in
    js:spawn* | js:execFile*)
      rc=0
      rdt_ix_word_to w "${ra[0]}" || rc=$?
      if ((rc == 2)); then
        rdt_ix_unplaceable "${ra[0]}" "the command given as"
        return 0
      fi
      ((rc == 0)) || return 0
      rdt_ix_shell "$w"
      argv=("$w")
      if ((${#ra[@]} > 1)) && [[ "${ra[1]}" == '['*']' ]]; then
        rdt_ix_list "${ra[1]}"
        argv+=(${RDT_IX_L[@]+"${RDT_IX_L[@]}"})
      fi
      rdt_ix_argv "${argv[@]}"
      return 0
      ;;
    rb:* | pl:*)
      if ((${#ra[@]} > 1)); then
        for a in "${ra[@]}"; do
          if rdt_ix_word_to w "$a"; then
            argv+=("$w")
          elif [[ "$a" == '['*']' ]]; then
            rdt_ix_list "$a"
            argv+=(${RDT_IX_L[@]+"${RDT_IX_L[@]}"})
          else
            argv+=("$RDT_IX_HOLE")
          fi
        done
        [[ "${rdt_ix_strict:-0}" != 1 || "${argv[0]:-}" != "$RDT_IX_HOLE" ]] || rdt_ix_unplaceable "${ra[0]}" "the command given as"
        rdt_ix_argv "${argv[@]}"
        return 0
      fi
      ;;
    *) ;;
  esac
  a="${ra[0]}"
  rc=0
  rdt_ix_word_to w "$a" || rc=$?
  if ((rc == 0)); then
    rdt_ix_shell "$w"
  elif ((rc == 2)); then
    rdt_ix_unplaceable "$a" "the command given as"
  elif [[ "$a" == '['*']' ]]; then
    rdt_ix_list "$a"
    [[ "${rdt_ix_strict:-0}" != 1 || "${RDT_IX_L[0]:-}" != "$RDT_IX_HOLE" ]] || rdt_ix_unplaceable "$a" "the command given as"
    rdt_ix_argv ${RDT_IX_L[@]+"${RDT_IX_L[@]}"}
  elif [[ "$lang" == py || "$lang" == js ]] && rdt_ix_value "$a" 0; then
    rdt_text_scan "$RDT_IX_VAL" 2 only
  elif [[ "${rdt_ix_strict:-0}" == 1 ]]; then
    rdt_ix_unplaceable "$a" "the command given as"
  fi
  return 0
}

rdt_ix_word_to() {
  [[ "$2" =~ $RDT_IX_PH_RE ]] || return 1
  [[ "${BASH_REMATCH[1]}" == [ud] ]] && return 2
  printf -v "$1" '%s' "${ix_v[BASH_REMATCH[2]]}"
}

rdt_ix_list() {
  local e w
  rdt_ix_split "${1:1:${#1}-2}" 0
  RDT_IX_L=()
  for e in ${RDT_IX_ARGS[@]+"${RDT_IX_ARGS[@]}"}; do
    if rdt_ix_word_to w "$e"; then RDT_IX_L+=("$w"); else RDT_IX_L+=("$RDT_IX_HOLE"); fi
  done
}

rdt_ix_argv() {
  (($#)) || return 0
  local k
  local -a q0=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"}) op=(${HOOK_SEG_REDIR_OP[@]+"${HOOK_SEG_REDIR_OP[@]}"})
  HOOK_SEG_WORD_QUOTED=()
  for ((k = 0; k < $#; k++)); do HOOK_SEG_WORD_QUOTED+=(2); done
  HOOK_SEG_REDIR_OP=()
  rdt_check_segment "$@"
  HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]}"})
  HOOK_SEG_REDIR_OP=(${op[@]+"${op[@]}"})
}

# shellcheck disable=SC2034 # false-positive: rdt_seg_feed is read by rdt_parse in bash-segment.sh
rdt_ix_shell() {
  local rdt_seg_feed=open
  rdt_charge_scan "$1"
  rdt_scan_substitutions "$1"
  rdt_parse "$1"
}
