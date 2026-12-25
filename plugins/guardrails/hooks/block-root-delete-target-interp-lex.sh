# shellcheck shell=bash

[[ -n "${_RDT_MOD_INTERP_LEX_LOADED:-}" ]] && return 0
_RDT_MOD_INTERP_LEX_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70
# shellcheck source=quoted-text.sh
source "$_RDT_DIR/quoted-text.sh" || exit 70

# shellcheck disable=SC2154 # false-positive: words and n come from rdt_check_segment's dynamic scope
rdt_interp_check() {
  local lang k j w c rest stdin=1 stop=0 last
  local -a code=() q0=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
  case "$2" in
    py | python* | pypy*) lang=py ;;
    node | nodejs) lang=js ;;
    perl*) lang=pl ;;
    *) lang=rb ;;
  esac
  for ((k = $1 + 1; k < n && stop == 0; k++)); do
    w="${words[k]}"
    case "$w" in
      -) break ;;
      --)
        if ((k + 1 < n)); then
          case "${words[k + 1]}" in
            - | /dev/stdin | /dev/fd/0 | /proc/self/fd/0) ;;
            *) stdin=0 ;;
          esac
        fi
        break
        ;;
      --?*)
        case "$lang:$w" in
          js:--eval | js:--print)
            code+=("${words[k + 1]-}")
            k=$((k + 1))
            stdin=0
            ;;
          js:--eval=* | js:--print=*)
            code+=("${w#*=}")
            stdin=0
            ;;
          py:--check-hash-based-pycs | js:--require | js:--import | js:--loader | js:--experimental-loader | js:--conditions | js:--input-type | js:--env-file | js:--title | rb:--encoding | rb:--external-encoding | rb:--internal-encoding)
            k=$((k + 1))
            ;;
          *) ;;
        esac
        ;;
      -?*)
        if [[ "$lang" == js ]]; then
          case "$w" in
            -e | -p | -pe | -ep)
              code+=("${words[k + 1]-}")
              k=$((k + 1))
              stdin=0
              ;;
            -r | -C) k=$((k + 1)) ;;
            *) ;;
          esac
          continue
        fi
        for ((j = 1; j < ${#w} && j < 32; j++)); do
          c="${w:j:1}"
          rest="${w:j+1}"
          case "$lang:$c" in
            py:c | pl:e | pl:E | rb:e)
              if [[ -n "$rest" ]]; then
                code+=("$rest")
              else
                code+=("${words[k + 1]-}")
                k=$((k + 1))
              fi
              stdin=0
              [[ "$lang" == py ]] && stop=1
              break
              ;;
            py:m)
              stdin=0
              stop=1
              break
              ;;
            py:W | py:X | pl:I | pl:M | pl:m | rb:r | rb:I | rb:C | rb:E)
              [[ -z "$rest" ]] && k=$((k + 1))
              break
              ;;
            pl:l | pl:0)
              [[ "$rest" =~ ^(x[0-9A-Fa-f]*|[0-7]*) ]]
              j=$((j + ${#BASH_REMATCH[0]}))
              ;;
            pl:[ixdDCVF] | rb:[xiWKTF0]) break ;;
            *) ;;
          esac
        done
        ((j >= 32 && j < ${#w})) && rdt_block "interp-unplaceable" "code after an option cluster too long to read (${w:0:40}...)"
        ;;
      *)
        if ((${#code[@]} == 0)); then
          case "$w" in
            /dev/stdin | /dev/fd/0 | /proc/self/fd/0) ;;
            *) stdin=0 ;;
          esac
        fi
        break
        ;;
    esac
  done
  if ((stdin && ${#code[@]} == 0)); then
    rdt_stdin_redir
    last=$RDT_IN_R
    if ((last >= 0)); then
      case "${HOOK_SEG_REDIR_OP[last]}" in
        '<<<') code+=("${HOOK_SEG_REDIR_TARGET[last]-}") ;;
        '<<' | '<<-') [[ -n "${rdt_hd_at-}" ]] && rdt_hd_prog "$((rdt_hd_at + RDT_IN_HD))" "${HOOK_SEG_REDIR_TARGET[last]-}" "$lang" ;;
        *) ;;
      esac
    fi
  fi
  local d0="$rdt_deleter"
  for c in ${code[@]+"${code[@]}"}; do
    rdt_ix_code "$lang" "$c"
  done
  rdt_deleter="$d0"
  HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]}"})
  return 0
}

# shellcheck disable=SC2034 # false-positive: rdt_hd_run is read by rdt_check_operand in operands.sh
rdt_ix_heredocs() {
  local rdt_hd_run=1 k m c st no d0="$rdt_deleter" unk0="$rdt_cd_unknown" ref0="$rdt_cd_refuse" here0="$RDT_HERE"
  local -a hdb=(${HOOK_HEREDOC_BODIES[@]+"${HOOK_HEREDOC_BODIES[@]}"}) ix=() lg=() sts=() heres=() bodies=() orig=() cls=()
  [[ "$1" != "${QT_SHELL-}" ]] || cls=(${QT_CLASS[@]+"${QT_CLASS[@]}"})
  for k in "${!rdt_hd_lang[@]}"; do
    for ((m = 0; m < ${#hdb[@]}; m++)); do
      c="${cls[m]:-s}"
      [[ "$c" == s || "$c" == "${rdt_hd_lang[k]}" || "$c" == "${rdt_hd_lang[k]}x" || ("$m" == "$k" && "$c" == t[012]) ]] || continue
      ix+=("$m")
      lg+=("${rdt_hd_lang[k]}")
      sts+=("${rdt_hd_st[k]-}")
      heres+=("${rdt_hd_here[k]-}")
    done
  done
  ((${#ix[@]})) || return 0
  RDT_IX_BODIES=()
  hook::_c_locale rdt_ix_slice "$1" "${ix[@]}"
  bodies=(${RDT_IX_BODIES[@]+"${RDT_IX_BODIES[@]}"})
  for k in "${!ix[@]}"; do
    c="${cls[ix[k]]:-s}"
    [[ "$c" == s ]] || bodies[k]="${QT_TEXT[ix[k]]}"
  done
  orig=(${RDT_ORIGINS[@]+"${RDT_ORIGINS[@]}"})
  for ((k = 0; k < ${#lg[@]}; k++)); do
    st="${sts[k]}"
    no="${st%% *}"
    st="${st#* }"
    rdt_cd_unknown="${st%% *}"
    RDT_HERE="${heres[k]:-any}"
    st="${st#* }"
    rdt_cd_refuse="${st%% *}"
    [[ "$no" =~ ^[0-9]+$ ]] || no=${#orig[@]}
    [[ "$rdt_cd_unknown" =~ ^[01]$ ]] || rdt_cd_unknown="$unk0"
    [[ "$rdt_cd_refuse" =~ ^[01]$ ]] || rdt_cd_refuse="$ref0"
    if [[ "${lg[k]}" == sh ]]; then
      rdt_shell_prog "${bodies[k]-}" 0
      orig=(${RDT_ORIGINS[@]+"${RDT_ORIGINS[@]}"})
      continue
    fi
    RDT_ORIGINS=(${orig[@]+"${orig[@]:0:no}"})
    c="${cls[ix[k]]:-s}"
    [[ "$1" != "${QT_SHELL-}" ]] || rdt_hd_seen[ix[k]]=1
    [[ "$c" != *x && "$c" != t[012] ]] || c=1
    rdt_ix_code "${lg[k]}" "${bodies[k]-}" "$c"
    RDT_ORIGINS=(${orig[@]+"${orig[@]}"})
  done
  rdt_cd_unknown="$unk0"
  rdt_cd_refuse="$ref0"
  RDT_HERE="$here0"
  rdt_deleter="$d0"
  return 0
}

# shellcheck disable=SC1003 # false-positive: '\' is a literal backslash; invoked through hook::_c_locale
rdt_ix_slice() {
  local t="$1" e s u q c b m bs='\' dl='$' bt='`'
  shift
  for m in "$@"; do
    e="${hdb[m]}"
    s="${e%% *}"
    e="${e#* }"
    u="${e%% *}"
    e="${e#* }"
    q="${e%% *}"
    e="${e#* }"
    c="${e%% *}"
    b="${t:s:u-s}"
    if [[ "$c" == 1 ]]; then
      b="${b%$'\n'}"
      if [[ "$b" == *$'\n'* ]]; then b="${b%$'\n'*}"$'\n'; else b=""; fi
    fi
    if [[ "$q" == 0 ]]; then
      b="${b//"$bs$bs"/$'\001'}"
      b="${b//"$bs"$'\n'/}"
      b="${b//"$bs$dl"/"$dl"}"
      b="${b//"$bs$bt"/"$bt"}"
      b="${b//$'\001'/"$bs"}"
    fi
    RDT_IX_BODIES+=("$b")
  done
}

# shellcheck disable=SC2034 # false-positive: ix_m is read by rdt_ix_code in interp-eval.sh
rdt_ix_lex() {
  local src="$1" r="" out="" at=0 ch re pfx raw kind mode ip tq cl apos="'" dq='"' bt='`' ce='*/'
  local -i ix_bdepth=0
  local re_beside=$'\001s([0-9]+)\002([ \t]|\\\\\r?\n)*$' re_beside_in=$'\001s([0-9]+)\002([[:space:]]|\\\\)*$' re_pct='^([xqQwWiI]?)([([{<])' re_q='^([qwx]?)([([{</|!~])'
  src="${src//$'\001'/}"
  src="${src//$'\002'/}"
  case "$lang" in
    py) re="^([^${dq}${apos}#]*)([${dq}${apos}#])" ;;
    js) re="^([^${dq}${apos}${bt}/]*)([${dq}${apos}${bt}/])" ;;
    rb) re="^([^${dq}${apos}${bt}#%]*)([${dq}${apos}${bt}#%])" ;;
    *) re="^([^${dq}${apos}${bt}#q]*)([${dq}${apos}${bt}#q])" ;;
  esac
  while :; do
    ((${#r} >= RDT_IX_NEAR)) || rdt_ix_more || :
    if [[ ! "$r" =~ $re ]]; then
      out+="$r"
      r=""
      rdt_ix_more || break
      continue
    fi
    rdt_deadline
    if ((${#out} > 2 * RDT_IX_NEAR)) && [[ "${out: -RDT_IX_NEAR}" == *$'\n'* ]]; then
      local _ix_fl="${out:0:-RDT_IX_NEAR}" _ix_op _ix_cl
      _ix_op="${_ix_fl//[([]/}"
      _ix_op="${_ix_op//\{/}"
      _ix_cl="${_ix_fl//[)]/}"
      _ix_cl="${_ix_cl//]/}"
      _ix_cl="${_ix_cl//\}/}"
      ix_bdepth=$((ix_bdepth + ${#_ix_cl} - ${#_ix_op}))
      ix_m+="$_ix_fl"
      out="${out: -RDT_IX_NEAR}"
    fi
    out+="${BASH_REMATCH[1]}"
    ch="${BASH_REMATCH[2]}"
    r="${r:${#BASH_REMATCH[0]}}"
    ((${#r} >= 8)) || rdt_ix_more || :
    kind=s mode=2 ip=n raw="" cl="$ch"
    case "$ch" in
      '#')
        if [[ "$lang" == pl && "$out" == *'$' ]]; then
          out+='#'
          continue
        fi
        rdt_ix_reach $'\n'
        [[ "$lang" != py && "${out##*$'\n'}" == */* ]] && ix_cm+="${r%%$'\n'*}"$'\n'
        r="${r#*$'\n'}"
        out+=$'\n'
        continue
        ;;
      /)
        if [[ "$r" == /* ]]; then
          rdt_ix_reach $'\n'
          [[ "${out##*$'\n'}" == */* ]] && ix_cm+="${r%%$'\n'*}"$'\n'
          r="${r#*$'\n'}"
          out+=$'\n'
        elif [[ "$r" == '*'* ]]; then
          r="${r:1}"
          rdt_ix_reach "$ce"
          [[ "${out##*$'\n'}" == */* ]] && ix_cm+="${r%%"$ce"*}"$'\n'
          r="${r#*"$ce"}"
          out+=' '
        else
          out+=/
        fi
        continue
        ;;
      %)
        if ! [[ "$r" =~ $re_pct ]]; then
          out+=%
          continue
        fi
        pfx="${BASH_REMATCH[1]}"
        cl="${BASH_REMATCH[2]}"
        r="${r:${#BASH_REMATCH[0]}}"
        case "$pfx" in
          x) kind=c ip=h ;;
          q) mode=1 ;;
          Q | '') ip=h ;;
          *) kind=x ;;
        esac
        ;;
      q)
        if [[ -n "$out" && "${out: -1}" == [A-Za-z0-9_\$@%\&\>:] ]] || ! [[ "$r" =~ $re_q ]]; then # portability-ok: a bash pattern bracket holding an escaped >, not a GNU grep word boundary
          out+=q
          continue
        fi
        pfx="${BASH_REMATCH[1]}"
        cl="${BASH_REMATCH[2]}"
        r="${r:${#BASH_REMATCH[0]}}"
        case "$pfx" in
          x) kind=c ip=p ;;
          '') mode=1 ;;
          q) ip=p ;;
          *) kind=x ;;
        esac
        ;;
      *)
        case "$lang:$ch" in
          py:*)
            tq="${out: -3}"
            ((${#out} < 3)) && tq="$out"
            if [[ "$tq" =~ (^|[^A-Za-z0-9_])([rRbBuUfF]{1,2})$ ]]; then
              pfx="${BASH_REMATCH[2]}"
              out="${out%"$pfx"}"
              [[ "$pfx" == *[rR]* ]] && mode=r
              [[ "$pfx" == *[fF]* ]] && ip=f
            fi
            if [[ "$r" == "$ch$ch"* ]]; then
              r="${r:2}"
              tq="$ch$ch$ch"
              rdt_ix_reach "$tq"
              raw="${r%%"$tq"*}"
              r="${r:${#raw}+3}"
              cl=""
            fi
            ;;
          js:"$bt") ip=t ;;
          rb:"$apos" | pl:"$apos") mode=1 ;;
          rb:"$bt") kind=c ip=h ;;
          pl:"$bt") kind=c ip=p ;;
          rb:*) ip=h ;;
          pl:*) ip=p ;;
          *) ;;
        esac
        ;;
    esac
    case "$cl" in
      '(') cl=')' ;;
      '[') cl=']' ;;
      '{') cl='}' ;;
      '<') cl='>' ;;
      *) ;;
    esac
    if [[ -n "$cl" ]]; then
      rdt_ix_until "$cl"
      raw="$RDT_IX_S"
    fi
    rdt_ix_decode "$mode" "$ip" "$raw"
    case "$kind:$RDT_IX_DK" in
      s:*) kind="$RDT_IX_DK" ;;
      c:u) kind=d ;;
      *) ;;
    esac
    if [[ "$lang$kind" == pys ]]; then
      if [[ "$out" =~ $re_beside ]]; then
        ix_v[BASH_REMATCH[1]]+="$RDT_IX_DV"
        continue
      elif [[ "$out" =~ $re_beside_in ]]; then
        local _ix_id="${BASH_REMATCH[1]}" _ix_no="${out//[([]/}" _ix_nc="${out//[)]/}"
        _ix_no="${_ix_no//\{/}"
        _ix_nc="${_ix_nc//]/}"
        _ix_nc="${_ix_nc//\}/}"
        if ((ix_bdepth + ${#_ix_nc} - ${#_ix_no} > 0)); then
          ix_v[_ix_id]+="$RDT_IX_DV"
          continue
        fi
      fi
    fi
    out+=$'\001'"$kind${#ix_v[@]}"$'\002'
    ix_v+=("$RDT_IX_DV")
    ix_k+=("$kind")
  done
  ix_m+="$out"
}

RDT_IX_NEAR=1024

rdt_ix_more() {
  ((at < ${#src})) || return 1
  r+="${src:at:4*RDT_IX_NEAR}"
  at=$((at + 4 * RDT_IX_NEAR))
}

rdt_ix_reach() {
  local seen=""
  while [[ "$seen$r" != *"$1"* ]]; do
    seen+="$r"
    r=""
    rdt_ix_more || {
      r="$seen$1"
      return 0
    }
  done
  r="$seen$r"
}

# shellcheck disable=SC1003 # false-positive: '\' is a literal backslash; invoked from rdt_ix_lex
rdt_ix_until() {
  local seg esc bs='\'
  RDT_IX_S=""
  while [[ -n "$r" ]] || rdt_ix_more; do
    ((${#r} > 1)) || rdt_ix_more || :
    seg="${r%%"$1"*}"
    esc="${r%%"$bs"*}"
    ((${#esc} < ${#seg})) && seg="$esc"
    RDT_IX_S+="$seg"
    r="${r:${#seg}}"
    [[ -n "$r" ]] || continue
    ((${#r} > 1)) || rdt_ix_more || :
    if [[ "$r" == "$bs"* ]]; then
      RDT_IX_S+="${r:0:2}"
      r="${r:2}"
    else
      r="${r:1}"
      return 0
    fi
  done
  return 0
}

# shellcheck disable=SC1003 # false-positive: the backslash is literal text
rdt_ix_decode() {
  local v="$3" bs='\' apos="'" dq='"' bt='`' sl='/' dl='$' ob='{' hs='#' k=s
  case "$1" in
    r) ;;
    1)
      v="${v//"$bs$bs"/$'\001'}"
      v="${v//"$bs$apos"/"$apos"}"
      v="${v//$'\001'/"$bs"}"
      ;;
    *)
      v="${v//"$bs$bs"/$'\001'}"
      v="${v//"$bs$apos"/"$apos"}"
      v="${v//"$bs$dq"/"$dq"}"
      v="${v//"$bs$bt"/"$bt"}"
      v="${v//"$bs$sl"/"$sl"}"
      v="${v//"$bs"$'\n'/}"
      v="${v//"${bs}t"/$'\t'}"
      v="${v//"${bs}n"/$'\n'}"
      v="${v//"${bs}r"/$'\r'}"
      [[ "$v" == *"$bs"* ]] && k=u
      v="${v//$'\001'/"$bs"}"
      ;;
  esac
  case "$2" in
    f)
      if [[ "$v" == *"$ob"* ]]; then
        [[ "$k" == u ]] || k=x
        v="${v//"$ob"/"$dl$ob"}"
      fi
      ;;
    t) [[ "$v" == *"$dl$ob"* && "$k" != u ]] && k=x ;;
    h)
      if [[ "$v" == *"$hs$ob"* || "$v" == *"$hs@"* || "$v" == *"$hs$dl"* ]]; then
        [[ "$k" == u ]] || k=x
        v="${v//"$hs$ob"/"$dl$ob"}"
        v="${v//"$hs@"/"$dl"}"
        v="${v//"$hs$dl"/"$dl"}"
      fi
      ;;
    p)
      if [[ "$v" == *[\$@]* ]]; then
        [[ "$k" == u ]] || k=x
        v="${v//@/"$dl"}"
      fi
      ;;
    *) ;;
  esac
  RDT_IX_DV="$v"
  RDT_IX_DK="$k"
}
