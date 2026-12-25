# shellcheck shell=bash

[[ -n "${_RDT_MOD_INTERP_LEX_LOADED:-}" ]] && return 0
_RDT_MOD_INTERP_LEX_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

# shellcheck disable=SC2034,SC2154 # false-positive: words, n, lang, code and stdin belong to the caller
rdt_interp_code() {
  local k j w c rest stop=0
  code=()
  stdin=1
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
        ((k + 1 < n)) && stdin=0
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
        if ((${#code[@]} == 0)) && [[ "$w" != /dev/stdin ]]; then stdin=0; fi
        break
        ;;
    esac
  done
  return 0
}

rdt_interp_check() {
  local lang c stdin last hd=""
  local -a code=() q0=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
  rdt_interp_code "$1" "$2"
  if ((stdin && ${#code[@]} == 0)); then
    rdt_stdin_redir
    last=$RDT_IN_R
    if ((last >= 0)); then
      case "${HOOK_SEG_REDIR_OP[last]}" in
        '<<<') code+=("${HOOK_SEG_REDIR_TARGET[last]-}") ;;
        '<<' | '<<-')
          if [[ -n "${rdt_hd_at-}" ]]; then
            hd="$((rdt_hd_at + RDT_IN_HD)):${HOOK_SEG_REDIR_TARGET[last]-}"
            rdt_hd_prog "${hd%%:*}" "${hd#*:}" "$lang"
          fi
          ;;
        *) ;;
      esac
    fi
  fi
  if guard::printed_stdout_kept; then
    if [[ -n "$hd" ]]; then
      rdt_text_out="j$lang$hd"
    elif ((${#code[@]})); then
      printf -v rdt_text_out '%s\n' "${code[@]}"
      rdt_text_out="i$lang$rdt_text_out"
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

rdt_printed_want() { rdt_names_deleter "${1,,}"; }

rdt_printed_prog() { rdt_shell_prog "$1" 0; }

rdt_printed_judge() {
  rdt_printed_want "$2" || return 0
  guard::printed_strings "$1" "$2" rdt_printed_want rdt_printed_prog || rdt_block "too-many-readings"
}

# shellcheck disable=SC2034 # false-positive: rdt_hd_run is read by rdt_check_operand in operands.sh
rdt_ix_heredocs() {
  local rdt_hd_run=1 k m st no d0="$rdt_deleter" unk0="$rdt_cd_unknown" ref0="$rdt_cd_refuse"
  local -a hdb=(${HOOK_HEREDOC_BODIES[@]+"${HOOK_HEREDOC_BODIES[@]}"}) ix=() lg=() sts=() bodies=() orig=()
  for k in "${!rdt_hd_lang[@]}"; do
    for ((m = 0; m < ${#hdb[@]}; m++)); do
      ix+=("$m")
      lg+=("${rdt_hd_lang[k]}")
      sts+=("${rdt_hd_st[k]-}")
    done
  done
  ((${#ix[@]})) || return 0
  RDT_IX_BODIES=()
  hook::_c_locale rdt_ix_slice "$1" "${ix[@]}"
  bodies=(${RDT_IX_BODIES[@]+"${RDT_IX_BODIES[@]}"})
  orig=(${RDT_ORIGINS[@]+"${RDT_ORIGINS[@]}"})
  for ((k = 0; k < ${#lg[@]}; k++)); do
    st="${sts[k]}"
    no="${st%% *}"
    st="${st#* }"
    rdt_cd_unknown="${st%% *}"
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
    rdt_ix_code "${lg[k]%+}" "${bodies[k]-}"
    [[ "${lg[k]}" == *+ ]] && rdt_printed_judge "${lg[k]%+}" "${bodies[k]-}"
    RDT_ORIGINS=(${orig[@]+"${orig[@]}"})
  done
  rdt_cd_unknown="$unk0"
  rdt_cd_refuse="$ref0"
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
  local r="$1" out="" ch re pfx raw kind mode ip tq cl apos="'" dq='"' bt='`' ce='*/'
  local re_pct='^([xqQwWiI]?)([([{<])' re_q='^([qwx]?)([([{</|!~])'
  r="${r//$'\001'/}"
  r="${r//$'\002'/}"
  case "$lang" in
    py) re="^([^${dq}${apos}#]*)([${dq}${apos}#])" ;;
    js) re="^([^${dq}${apos}${bt}/]*)([${dq}${apos}${bt}/])" ;;
    rb) re="^([^${dq}${apos}${bt}#%]*)([${dq}${apos}${bt}#%])" ;;
    *) re="^([^${dq}${apos}${bt}#q]*)([${dq}${apos}${bt}#q])" ;;
  esac
  while [[ "$r" =~ $re ]]; do
    rdt_deadline
    out+="${BASH_REMATCH[1]}"
    ch="${BASH_REMATCH[2]}"
    r="${r:${#BASH_REMATCH[0]}}"
    kind=s mode=2 ip=n raw="" cl="$ch"
    case "$ch" in
      '#')
        if [[ "$lang" == pl && "$out" == *'$' ]]; then
          out+='#'
          continue
        fi
        [[ "$lang" != py && "${out##*$'\n'}" == */* ]] && ix_cm+="${r%%$'\n'*}"$'\n'
        if [[ "$r" == *$'\n'* ]]; then r="${r#*$'\n'}"; else r=""; fi
        out+=$'\n'
        continue
        ;;
      /)
        if [[ "$r" == /* ]]; then
          [[ "${out##*$'\n'}" == */* ]] && ix_cm+="${r%%$'\n'*}"$'\n'
          if [[ "$r" == *$'\n'* ]]; then r="${r#*$'\n'}"; else r=""; fi
          out+=$'\n'
        elif [[ "$r" == '*'* ]]; then
          r="${r:1}"
          [[ "${out##*$'\n'}" == */* ]] && ix_cm+="${r%%"$ce"*}"$'\n'
          if [[ "$r" == *"$ce"* ]]; then r="${r#*"$ce"}"; else r=""; fi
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
              raw="${r%%"$tq"*}"
              if [[ "$raw" == "$r" ]]; then r=""; else r="${r:${#raw}+3}"; fi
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
    out+=$'\001'"$kind${#ix_v[@]}"$'\002'
    ix_v+=("$RDT_IX_DV")
    ix_k+=("$kind")
  done
  ix_m="$out$r"
}

# shellcheck disable=SC1003 # false-positive: '\' is a literal backslash; invoked from rdt_ix_lex
rdt_ix_until() {
  local seg esc bs='\'
  RDT_IX_S=""
  while [[ -n "$r" ]]; do
    seg="${r%%"$1"*}"
    esc="${r%%"$bs"*}"
    ((${#esc} < ${#seg})) && seg="$esc"
    RDT_IX_S+="$seg"
    r="${r:${#seg}}"
    [[ -n "$r" ]] || return 0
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
