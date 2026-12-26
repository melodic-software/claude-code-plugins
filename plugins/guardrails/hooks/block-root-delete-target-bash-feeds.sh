# shellcheck shell=bash

[[ -n "${_RDT_MOD_BASH_FEEDS_LOADED:-}" ]] && return 0
_RDT_MOD_BASH_FEEDS_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_segment() {
  local rdt_is_extra=${HOOK_SEG_EXTRA:-0}
  local -a rdt_sw=() rdt_sq=()
  local rdt_si rdt_sx rdt_sqv
  for ((rdt_si = 1; rdt_si <= $#; rdt_si++)); do
    rdt_sx=${!rdt_si}
    rdt_sqv=${HOOK_SEG_WORD_QUOTED[rdt_si - 1]:-0}
    if [[ "$rdt_sqv" != 2 ]]; then
      case "$rdt_sx" in
        '<('* | '>('*) continue ;;
        *'$('*) rdt_sx="${rdt_sx%%'$('*}\$" ;;
        *'`'*)
          rdt_sx="${rdt_sx%%'`'*}"
          [[ -n "$rdt_sx" ]] || continue
          ;;
        *) ;;
      esac
    fi
    rdt_sw+=("$rdt_sx")
    rdt_sq+=("$rdt_sqv")
  done
  HOOK_SEG_WORD_QUOTED=(${rdt_sq[@]+"${rdt_sq[@]}"})
  set -- ${rdt_sw[@]+"${rdt_sw[@]}"}
  local rdt_in_prev="$rdt_prev" rdt_in_dec="$rdt_dec_prev" rdt_in_text="$rdt_text_prev"
  if ((rdt_is_extra)); then
    rdt_in_prev="$rdt_raw_prev"
    rdt_in_dec="$rdt_raw_dec_prev"
    rdt_in_text="$rdt_raw_text_prev"
  else
    rdt_raw_prev="$rdt_prev"
    rdt_raw_dec_prev="$rdt_dec_prev"
    rdt_raw_text_prev="$rdt_text_prev"
  fi
  local rdt_seg_feed="$rdt_feed_in" j rdt_hd_at="$rdt_hd_n" rdt_dec_feed="$rdt_in_dec" rdt_dec_out=0
  local rdt_text_feed="$rdt_in_text" rdt_text_out="" rdt_head_i=1 rdt_head
  while ((rdt_head_i <= $#)) && [[ "${!rdt_head_i}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do
    rdt_head_i=$((rdt_head_i + 1))
  done
  rdt_head="${!rdt_head_i-}"
  rdt_head="${rdt_head##*/}"
  rdt_head="${rdt_head,,}"
  rdt_head="${rdt_head%.exe}"
  rdt_head_i=$((rdt_head_i - 1))
  if ((rdt_flat == 0)); then
    rdt_seg_feed=open
  elif [[ -n "$rdt_in_prev" ]]; then
    rdt_seg_feed="$rdt_in_prev"
    [[ "$rdt_feed_in" == none || "$rdt_feed_in" == "$rdt_in_prev" ]] || rdt_seg_feed=open
  fi
  for ((j = 0; j < ${#HOOK_SEG_REDIR_OP[@]}; j++)); do
    [[ "${HOOK_SEG_REDIR_OP[j]}" == '<<' || "${HOOK_SEG_REDIR_OP[j]}" == '<<-' ]] && rdt_hd_n=$((rdt_hd_n + 1))
    if [[ "${HOOK_SEG_REDIR_OP[j]}" == '<'* && "${HOOK_SEG_REDIR_FD[j]:-0}" == 0 ]]; then
      rdt_seg_feed=open
      rdt_dec_feed=0
      # shellcheck disable=SC2034 # false-positive: rdt_text_feed is read by rdt_parse in bash-segment.sh
      rdt_text_feed=""
    fi
  done
  local rdt_saved_prev="$rdt_prev"
  rdt_dec_class "$@"
  ((rdt_dec_out && rdt_sink)) && rdt_block "decoder-sink"
  ((rdt_sink_lit)) && rdt_dec_grep
  rdt_feed_class "$@"
  rdt_text_class "$@"
  rdt_check_segment "$@"
  if ((rdt_is_extra)); then
    [[ -n "$rdt_saved_prev" && "$rdt_prev" != open ]] && rdt_prev="$rdt_saved_prev"
    ((rdt_dec_out)) && rdt_dec_prev=1
    [[ -n "$rdt_text_prev" ]] || rdt_text_prev=$rdt_text_out
  else
    rdt_dec_prev=$rdt_dec_out
    rdt_text_prev=$rdt_text_out
  fi
}

rdt_dec_grep() {
  case "$rdt_head" in
    grep | egrep | fgrep) rdt_dec_wait=0 ;;
    *)
      ((rdt_dec_wait)) && rdt_block "decoder-sink"
      rdt_dec_wait=$rdt_dec_out
      ;;
  esac
  return 0
}

# shellcheck disable=SC1003 # false-positive: '\' compares a literal backslash char, not a quote escape
rdt_bq_quoted() {
  local s="$1" o="" c q=""
  local -i i
  [[ "$s" == *$'\n'* || "$s" == *'<<'* || "$s" == *"\$'"* ]] && return 1
  for ((i = 0; i < ${#s}; i++)); do
    c="${s:i:1}"
    if [[ "$q" == "'" ]]; then
      [[ "$c" == "'" ]] && q=""
      continue
    fi
    if [[ "$c" == '\' ]]; then
      o+="${s:i:2}"
      i=$((i + 1))
      continue
    fi
    case "$c" in
      '"') if [[ "$q" == '"' ]]; then q=""; else q='"'; fi ;;
      "'") [[ "$q" == '"' ]] || q="'" ;;
      *) ;;
    esac
    [[ "$q" == "'" ]] || o+="$c"
  done
  [[ -z "$q" ]] || return 1
  case "$o" in
    *'`'* | *'$('* | *'${'* | *'<('* | *'>('*) return 1 ;;
    *) return 0 ;;
  esac
}

rdt_text_class() {
  rdt_text_out=""
  case "${*,,}" in
    *echo* | *printf* | *cat*) ;;
    *) return 0 ;;
  esac
  local -a words=("$@")
  local n=$# i=$rdt_head_i k w out
  ((i < n)) || return 0
  case "$rdt_head" in
    echo | printf | cat) ;;
    *) return 0 ;;
  esac
  for ((k = 0; k < ${#HOOK_SEG_REDIR_OP[@]}; k++)); do
    [[ "${HOOK_SEG_REDIR_OP[k]}" == '>'* && "${HOOK_SEG_REDIR_FD[k]:-1}" == 1 ]] && return 0
  done
  i=$((i + 1))
  case "$rdt_head" in
    echo)
      while ((i < n)) && [[ "${words[i]}" =~ ^-[neE]+$ ]]; do
        i=$((i + 1))
      done
      rdt_text_out="e${words[*]:i}"
      ;;
    printf)
      [[ "${words[i]-}" == -- ]] && i=$((i + 1))
      ((i < n)) || return 0
      w="${words[i]}"
      [[ "$w" == -* || "$w" =~ %[^sb%] || "$w" =~ %$ ]] && return 0
      if ((${#w} * (n - i) + ${#*} > MAX_COMMAND_LEN)); then
        rdt_text_out=x
        return 0
      fi
      # shellcheck disable=SC2059 # false-positive: the command's own format, written out as that printf would
      printf -v out -- "$w" ${words[@]+"${words[@]:i+1}"} 2>/dev/null || return 0
      rdt_text_out="t$out"
      ;;
    *)
      for (( ; i < n; i++)); do
        [[ "${words[i]}" == - ]] || return 0
      done
      rdt_stdin_redir
      ((RDT_IN_R >= 0)) || return 0
      case "${HOOK_SEG_REDIR_OP[RDT_IN_R]}" in
        '<<' | '<<-') [[ -n "${rdt_hd_at-}" ]] && rdt_text_out="h$((rdt_hd_at + RDT_IN_HD)):${HOOK_SEG_REDIR_TARGET[RDT_IN_R]-}" ;;
        '<<<') rdt_text_out="t${HOOK_SEG_REDIR_TARGET[RDT_IN_R]-}" ;;
        *) ;;
      esac
      ;;
  esac
  return 0
}

rdt_dec_class() {
  if ((rdt_dec_feed == 0)); then
    case "${*,,}" in
      *base64* | *base32* | *basenc* | *xxd*) ;;
      *) return 0 ;;
    esac
  fi
  local -a words=("$@")
  local n=$# i=$rdt_head_i k w c dec=0 ops=0
  ((i < n)) || return 0
  for ((k = 0; k < ${#HOOK_SEG_REDIR_OP[@]}; k++)); do
    [[ "${HOOK_SEG_REDIR_OP[k]}" == '>'* && "${HOOK_SEG_REDIR_FD[k]:-1}" == 1 ]] && return 0
  done
  case "$rdt_head" in
    base64 | base32 | basenc)
      for ((k = i + 1; k < n; k++)); do
        w="${words[k]}"
        case "$w" in
          --) break ;;
          --d*) dec=1 ;;
          --o*) return 0 ;;
          --*) ;;
          -?*)
            for ((c = 1; c < ${#w}; c++)); do
              case "${w:c:1}" in
                [dD]) dec=1 ;;
                o) return 0 ;;
                [bw]) break ;;
                *) ;;
              esac
            done
            ;;
          *) ;;
        esac
      done
      ;;
    xxd)
      for ((k = i + 1; k < n; k++)); do
        w="${words[k]}"
        if ((ops == 0)) && [[ "$w" == -?* ]]; then
          case "$w" in
            -r*) dec=1 ;;
            -[cglosnR] | -cols | -groupsize | -len | -offset | -seek | -name) k=$((k + 1)) ;;
            *) ;;
          esac
        else
          ops=$((ops + 1))
          ((ops == 2)) && [[ "$w" != - ]] && return 0
        fi
      done
      ;;
    less | more | most) ;;
    *) dec="$rdt_dec_feed" ;;
  esac
  rdt_dec_out=$dec
  return 0
}

rdt_feed_class() {
  rdt_prev=open
  ((rdt_flat)) || return 0
  local -a words=("$@") RDT_SRC_WORDS=("$@")
  local n=$# i=$rdt_head_i w
  ((i < n)) || return 0
  case "$rdt_head" in
    find)
      rdt_find_scan "$i"
      ((RDT_FIND_OUT)) || return 0
      if ((RDT_FIND_Z)); then
        rdt_prev="fz${#RDT_FW[@]}:${#RDT_FIND_SW[@]}"
      else
        rdt_prev="f${#RDT_FW[@]}:${#RDT_FIND_SW[@]}"
      fi
      RDT_FW+=(${RDT_FIND_SW[@]+"${RDT_FIND_SW[@]}"})
      RDT_FRAW+=(${RDT_FIND_RAW[@]+"${RDT_FIND_RAW[@]}"})
      RDT_FQ+=(${RDT_FIND_SQ[@]+"${RDT_FIND_SQ[@]}"})
      for w in ${RDT_FIND_SW[@]+"${RDT_FIND_SW[@]}"}; do
        rdt_is_source_word "$w" && RDT_FSRC+=("$w") || RDT_FSRC+=("")
      done
      ;;
    git)
      [[ "${words[i + 1]-}" == ls-files ]] || return 0
      for ((i = i + 2; i < n; i++)); do
        [[ "${words[i]}" == --f[o]* ]] && return 0
      done
      rdt_prev=g
      ;;
    *)
      if rdt_line_filter "${words[@]:i}"; then
        if [[ "$rdt_seg_feed" == fz* && $RDT_FILTER_Z -eq 0 ]]; then
          rdt_prev="f${rdt_seg_feed#fz}"
        else
          rdt_prev="$rdt_seg_feed"
        fi
      fi
      ;;
  esac
  return 0
}

rdt_line_filter() {
  local c="${1##*/}" f="" a="" w k=2 e=0 max=0
  RDT_FILTER_Z=0
  c="${c,,}"
  c="${c%.exe}"
  case "$c" in
    grep | egrep | fgrep) f=vixwEFGPsqz a=ef max=1 ;;
    sort) f=bdfghiMnRrsuVz a=kt ;;
    uniq) f=diuz ;;
    head | tail) f=z a=n ;;
    *) return 1 ;;
  esac
  while ((k <= $#)); do
    w="${!k}"
    if [[ "$w" == -- ]]; then
      k=$((k + 1))
      break
    elif [[ "$w" =~ ^-[$f]+$ ]]; then
      [[ "$w" == *z* ]] && RDT_FILTER_Z=1
    elif [[ -n "$a" && "$w" =~ ^-[$f]*[$a](.*)$ ]]; then
      [[ "${w%"${BASH_REMATCH[1]}"}" == *z* ]] && RDT_FILTER_Z=1
      e=1
      [[ -n "${BASH_REMATCH[1]}" ]] || k=$((k + 1))
    elif [[ "$c" == head || "$c" == tail ]] && [[ "$w" =~ ^-[0-9]+$ ]]; then
      :
    elif [[ "$w" == -* ]]; then
      return 1
    else
      break
    fi
    k=$((k + 1))
  done
  ((e)) && max=0
  (($# - k + 1 <= max))
}

rdt_feed_judge() {
  local o l k zok=0
  local -a RDT_SRC_WORDS=()
  case "$1" in
    fz*:* | f*:*)
      [[ "$1" == fz*:* && "${2:-0}" == 1 ]] && zok=1
      o="${1#f}"
      o="${o#z}"
      l="${o#*:}"
      o="${o%%:*}"
      for ((k = o; k < o + l; k++)); do
        # shellcheck disable=SC2034 # false-positive: read by rdt_is_source_word in operands.sh
        RDT_SRC_WORDS=("${RDT_FSRC[k]}")
        if ((zok)); then
          rdt_delete_operand "${RDT_FW[k]}" "${RDT_FQ[k]}"
        else
          rdt_delete_operand "${RDT_FRAW[k]}" "${RDT_FQ[k]}"
        fi
      done
      ;;
    g) rdt_delete_operand "$RDT_LS_ENTRY" 2 ;;
    *) rdt_block "pipeline-feed" ;;
  esac
  return 0
}

rdt_xargs_check() {
  local k=$(($1 + 1)) c w x name hit src="$rdt_seg_feed" rdt_deleter=0 rdt_fed=1 null=0 rep="" j
  local -a q0=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
  while ((k < n)); do
    w="${words[k]}"
    case "$w" in
      --)
        k=$((k + 1))
        break
        ;;
      --?*)
        name="${w#--}"
        name="${name%%=*}"
        hit=""
        for x in arg-file delimiter max-args max-chars max-procs process-slot-var eof replace max-lines null open-tty interactive no-run-if-empty verbose show-limits exit version help; do
          if [[ "$x" == "$name" ]]; then
            hit="$x"
            break
          fi
          if [[ "$x" == "$name"* ]]; then
            [[ -z "$hit" ]] || return 0
            hit="$x"
          fi
        done
        [[ -n "$hit" ]] || return 0
        [[ "$hit" == arg-file ]] && src=open
        [[ "$hit" == null ]] && null=1
        [[ "$hit" == delimiter ]] && null=0
        if [[ "$hit" == replace ]]; then
          if [[ "$w" == *=* && -n "${w#*=}" ]]; then
            rep="${w#*=}"
          else
            rep='{}'
          fi
        fi
        case "$hit" in
          arg-file | delimiter | max-args | max-chars | max-procs | process-slot-var)
            [[ "$w" == *=* ]] || k=$((k + 1))
            ;;
          *) ;;
        esac
        ;;
      -?*)
        for ((c = 1; c < ${#w}; c++)); do
          x="${w:c:1}"
          case "$x" in
            [0oprtx]) [[ "$x" == 0 ]] && null=1 ;;
            i)
              if ((c + 1 < ${#w})); then
                rep="${w:c+1}"
              else
                rep='{}'
              fi
              break
              ;;
            [el]) break ;;
            [adEIJLnPRSs])
              [[ "$x" == a ]] && src=open
              [[ "$x" == d ]] && null=0
              if [[ "$x" == I ]]; then
                if ((c + 1 < ${#w})); then
                  rep="${w:c+1}"
                else
                  k=$((k + 1))
                  rep="${words[k]-}"
                fi
              else
                ((c + 1 < ${#w})) || k=$((k + 1))
              fi
              break
              ;;
            *) return 0 ;;
          esac
        done
        ;;
      *) break ;;
    esac
    k=$((k + 1))
  done
  ((k < n)) || return 0
  local cmd0="${words[k]##*/}"
  cmd0="${cmd0,,}"
  cmd0="${cmd0%.exe}"
  case "$cmd0" in
    rm | rmdir | unlink) ;;
    *) null=0 ;;
  esac
  if [[ -n "$rep" ]]; then
    for ((j = k; j < n; j++)); do
      [[ "${words[j]}" == *"$rep"* && (j -eq k || "${words[j]}" != "$rep") ]] && null=0
    done
  fi
  HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]:k}"})
  rdt_check_segment "${words[@]:k}"
  HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]}"})
  ((rdt_deleter)) && rdt_feed_judge "$src" "$null"
  return 0
}

rdt_parallel_check() {
  # shellcheck disable=SC2034 # false-positive: rdt_fed is read by rdt_check_segment in bash-segment.sh
  local k j e=$n w pk=p text args=0 files=0 null=0 safe_rep=1 rdt_deleter=0 rdt_fed=1
  local -a starts=() q0=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
  for ((k = $1 + 1; k < n; k++)); do
    case "${words[k]}" in
      ::: | :::+)
        ((k < e)) && e=$k
        args=1
        ;;
      :::: | ::::+)
        ((k < e)) && e=$k
        files=1
        ;;
      *) ;;
    esac
  done
  for ((k = $1 + 1; k < e; k++)); do
    w="${words[k]}"
    if [[ "$w" == -- ]]; then
      pk=p
    elif [[ "$w" == -?* ]]; then
      [[ "$w" == --a* || "$w" =~ ^-[^-]*a ]] && files=1
      [[ "$w" == --null || "$w" == -0 ]] && null=1
      [[ "$w" == --delimiter || "$w" == --delimiter=* || "$w" == -d || "$w" == -d?* ]] && null=0
      case "$w" in
        -0 | --null | -k | --keep-order | -u | --ungroup | -q | --quote | -v | --verbose | -r | --no-run-if-empty | --will-cite | -m | --xargs | -X | --group | --line-buffer | --tag | --bar | --eta | --progress | --noswap | -j?* | --jobs=* | -P?* | --max-procs=* | -n?* | --max-args=* | -N?* | -L?* | --max-lines=* | --halt=* | --retries=* | --timeout=* | --delay=* | --memfree=* | --load=* | --nice=* | -d?* | --delimiter=* | -a?* | --arg-file=*)
          pk=p
          ;;
        -j | --jobs | -P | --max-procs | -n | --max-args | -N | -L | --halt | --retries | --timeout | --delay | --memfree | --load | --nice | -d | --delimiter | -a | --arg-file)
          k=$((k + 1))
          pk=p
          ;;
        *)
          safe_rep=0
          pk=o
          ;;
      esac
    else
      starts+=("$k")
      [[ "$pk" == o ]] || break
      pk=a
    fi
  done
  for k in ${starts[@]+"${starts[@]}"}; do
    HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]:k:e-k}"})
    rdt_check_segment "${words[@]:k:e-k}"
    HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]}"})
    text="${words[k]}"
    for ((j = k + 1; j < e; j++)); do
      text+=" ${words[j]}"
    done
    rdt_charge_scan "$text"
    rdt_parse "$text"
  done
  if ((${#starts[@]})); then
    local pcmd="${words[starts[0]]##*/}"
    pcmd="${pcmd,,}"
    pcmd="${pcmd%.exe}"
    case "$pcmd" in
      rm | rmdir | unlink) ;;
      *) safe_rep=0 ;;
    esac
    for ((j = starts[0] + 1; j < e; j++)); do
      [[ ("${words[j]}" == *'{'* || "${words[j]}" == *'}'*) && "${words[j]}" != '{}' ]] && safe_rep=0
    done
  fi
  if ((rdt_deleter)); then
    if ((files)); then
      rdt_feed_judge open
    elif ((args)); then
      for ((k = e + 1; k < n; k++)); do
        case "${words[k]}" in
          ::: | :::+) ;;
          *) rdt_delete_operand "${words[k]}" "${q0[k]:-0}" ;;
        esac
      done
    else
      rdt_feed_judge "$rdt_seg_feed" "$((null && safe_rep))"
    fi
  fi
  for ((k = e + 1; k < n; k++)); do
    case "${words[k]}" in
      ::: | :::+ | :::: | ::::+) ;;
      *) rdt_names_deleter "${words[k],,}" && rdt_parse "${words[k]}" ;;
    esac
  done
  HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]}"})
  return 0
}
