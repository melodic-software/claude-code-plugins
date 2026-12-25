# shellcheck shell=bash

[[ -n "${_RDT_MOD_BASH_SUBST_LOADED:-}" ]] && return 0
_RDT_MOD_BASH_SUBST_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70
: "${rdt_ix_soft:=0}"

# shellcheck disable=SC2034,SC2154 # false-positive: words and n come from rdt_check_segment; rdt_sink belongs to rdt_parse
rdt_sink_check() {
  local k=$(($1 + 1)) b w c=0 s=0 last=$((n - 1)) split=0 open=0
  local -a herestr=() q0=()
  ((${rdt_flat:-1})) || open=1
  [[ "${words[last]}" == *'$' && "${HOOK_SEG_WORD_QUOTED[last]:-0}" == 0 ]] && split=$open
  if (($1 == last && split)); then
    rdt_sink=1
    return 0
  fi
  b="${words[$1]##*/}"
  b="${b,,}"
  b="${b%.exe}"
  case "$b" in
    eval)
      ((open && (k >= n || split))) && rdt_sink=1
      return 0
      ;;
    source | .) ;;
    bash | sh | zsh | dash | ksh | mksh)
      while ((k < n)); do
        w="${words[k]}"
        case "$w" in
          -- | -)
            k=$((k + 1))
            break
            ;;
          -o | +o | -O | +O | --rcfile | --init-file) k=$((k + 2)) ;;
          [-+]?*)
            if [[ "$w" =~ ^-[A-Za-z]+$ ]]; then
              [[ "$w" == *c* ]] && c=1
              [[ "$w" == *s* ]] && s=1
            fi
            k=$((k + 1))
            ;;
          *) break ;;
        esac
      done
      if ((c)); then
        ((open && (k >= n || (split && k == last)))) && rdt_sink=1
        return 0
      fi
      ;;
    *) return 0 ;;
  esac
  ((s || k >= n)) || [[ "${words[k]}" == /dev/stdin || "${words[k]}" == /dev/fd/0 || "${words[k]}" == /proc/self/fd/0 ]] || return 0
  ((${rdt_dec_feed:-0})) && rdt_block "decoder-sink"
  ((open && k >= n)) && rdt_sink=1
  local r hd prog="" has=0 dec=0
  rdt_stdin_redir
  r=$RDT_IN_R hd=$RDT_IN_HD
  if ((r >= 0)); then
    case "${HOOK_SEG_REDIR_OP[r]}" in
      '<<' | '<<-') [[ -n "${rdt_hd_at-}" ]] && rdt_hd_prog "$((rdt_hd_at + hd))" "${HOOK_SEG_REDIR_TARGET[r]-}" sh ;;
      '<<<')
        prog="${HOOK_SEG_REDIR_TARGET[r]-}"
        has=1
        ;;
      *) ;;
    esac
  else
    case "${rdt_text_feed:-}" in
      [et]*)
        prog="${rdt_text_feed:1}"
        has=1
        [[ "$rdt_text_feed" == e* ]] && dec=1
        ;;
      h*)
        w="${rdt_text_feed:1}"
        rdt_hd_prog "${w%%:*}" "${w#*:}" sh
        ;;
      x) rdt_block "eval-too-long" ;;
      *) ;;
    esac
  fi
  for ((c = 0; c < ${#HOOK_SEG_REDIR_OP[@]}; c++)); do
    ((c == r && has)) && continue
    [[ "${HOOK_SEG_REDIR_OP[c]}" == '<<<' && "${HOOK_SEG_REDIR_FD[c]:-0}" == 0 ]] || continue
    case "${HOOK_SEG_REDIR_TARGET[c]}" in
      *'$('* | *'`'*) herestr+=("${HOOK_SEG_REDIR_TARGET[c]}") ;;
      *) ;;
    esac
  done
  ((${#herestr[@]} || has)) || return 0
  q0=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
  for w in ${herestr[@]+"${herestr[@]}"}; do
    rdt_charge_scan "$w"
    rdt_parse "$w"
  done
  ((has)) && rdt_shell_prog "$prog" "$dec"
  HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]}"})
  return 0
}

rdt_stdin_redir() {
  local c nh=0
  RDT_IN_R=-1 RDT_IN_HD=-1
  for ((c = 0; c < ${#HOOK_SEG_REDIR_OP[@]}; c++)); do
    [[ "${HOOK_SEG_REDIR_OP[c]}" == '<<' || "${HOOK_SEG_REDIR_OP[c]}" == '<<-' ]] && nh=$((nh + 1))
    [[ "${HOOK_SEG_REDIR_OP[c]}" == '<'* && "${HOOK_SEG_REDIR_FD[c]:-0}" == 0 ]] || continue
    RDT_IN_R=$c
    RDT_IN_HD=$((nh - 1))
  done
  return 0
}

# shellcheck disable=SC2034 # false-positive: rdt_hd_lang, rdt_hd_st and rdt_hd_here belong to rdt_parse in bash-segment.sh
rdt_hd_prog() {
  rdt_hd_lang[$1]="$3"
  rdt_hd_st[$1]="${#RDT_ORIGINS[@]} $rdt_cd_unknown $rdt_cd_refuse $2"
  rdt_here_to "rdt_hd_here[$1]" "$RDT_HERE"
}

rdt_shell_prog() {
  local rdt_text_feed="" rdt_seg_feed=none rdt_dec_feed=0 t="$1" d
  local HOOK_BPS_SPAN="$RDT_BPS_SPAN"
  rdt_charge_scan "$t"
  rdt_scan_substitutions "$t"
  rdt_parse "$t"
  if (($2)) && [[ "$t" == *\\* ]]; then
    printf -v d '%b' "$t"
    [[ "$d" == "$t" ]] || rdt_shell_prog "$d" 0
  fi
  return 0
}

rdt_names_deleter() {
  case "$1" in
    *rm* | *-delete* | *.delete* | *unlink* | *rsync* | *robocopy* | *worktree* | *remove* | *mv* | *truncate* | \
      *shred* | *of=* | *base64* | *base32* | *basenc* | *xxd* | *cmd*rd*) return 0 ;;
    *) return 1 ;;
  esac
}

# shellcheck disable=SC2034 # false-positive: rdt_seg_feed, rdt_dec_feed, and rdt_text_feed are read by rdt_parse in bash-segment.sh
rdt_scan_body() {
  local b="$1" rdt_seg_feed=open rdt_dec_feed=0 rdt_text_feed=""
  [[ -n "$b" ]] || return 0
  local HOOK_BPS_SPAN="$RDT_BPS_SPAN"
  rdt_names_deleter "${b,,}" || return 0
  ((rdt_ix_soft == 0)) || hook::bash_parse_segments_shfmt "$b" : 1 || return 0
  rdt_charge_scan "$b" bodies-too-long
  rdt_parse "$b"
}

# shellcheck disable=SC1003 # false-positive: '\' compares a literal backslash char, not a quote escape
rdt_scan_substitutions() {
  local s="$1" q="" c nx
  [[ "$s" == *'$('* || "$s" == *'`'* || "$s" == *'<<'* ]] || return 0
  local -i len=${#s} i=0 pd=0 sd=0 k st ansi=0 hok hs
  local -a st_start=() st_q=() st_kind=() hd_delim=() hd_strip=()
  local hd line lc body chunk skip
  local -a hd_body=()
  local p_unq=$'[\n<\\\\#"\'$()`]*' p_dq=$'[\\\\"$`]*' p_ansi=$'[\'\\\\]*'
  while ((i < len)); do
    c="${s:i:1}"
    if [[ -z "$q" && "$c" == $'\n' ]] && ((${#hd_delim[@]})); then
      i=$((i + 1))
      hd_body=()
      for ((k = 0; k < ${#hd_delim[@]}; k++)); do
        body=""
        while ((i < len)); do
          line="${s:i:256}"
          [[ "$line" == *$'\n'* ]] || line="${s:i}"
          line="${line%%$'\n'*}"
          i=$((i + ${#line} + 1))
          lc="$line"
          if ((hd_strip[k])); then
            while [[ "$lc" == $'\t'* ]]; do lc="${lc#?}"; done
          fi
          [[ "$lc" == "${hd_delim[k]}" ]] && break
          body+="$line"$'\n'
        done
        hd_body+=("$body")
      done
      for body in "${hd_body[@]}"; do
        rdt_scan_substitutions "$body"
      done
      hd_delim=()
      hd_strip=()
      continue
    fi
    if [[ -z "$q" && "$c" == '<' && "${s:i+1:1}" == '<' && "${s:i+2:1}" != '<' ]] &&
      { ((i == 0)) || [[ "${s:i-1:1}" != '<' ]]; }; then
      hok=1
      for ((k = 0; k < pd; k++)); do
        ((st_kind[k] == 1)) || {
          hok=0
          break
        }
      done
      if ((hok)); then
        i=$((i + 2))
        hs=0
        hd=""
        if [[ "${s:i:1}" == '-' ]]; then
          hs=1
          i=$((i + 1))
        fi
        while [[ "${s:i:1}" == ' ' || "${s:i:1}" == $'\t' ]]; do i=$((i + 1)); done
        while ((i < len)); do
          c="${s:i:1}"
          case "$c" in
            ' ' | $'\t' | $'\n' | ';' | '&' | '|' | '<' | '>' | '(' | ')' | '`') break ;;
            "'" | '"')
              i=$((i + 1))
              while ((i < len)) && [[ "${s:i:1}" != "$c" ]]; do
                hd+="${s:i:1}"
                i=$((i + 1))
              done
              i=$((i + 1))
              ;;
            '\')
              hd+="${s:i+1:1}"
              i=$((i + 2))
              ;;
            *)
              hd+="$c"
              i=$((i + 1))
              ;;
          esac
        done
        hd_delim+=("$hd")
        hd_strip+=("$hs")
        continue
      fi
    fi
    if [[ "$q" == "'" ]]; then
      if ((ansi)) && [[ "$c" == '\' ]]; then
        i=$((i + 2))
        continue
      fi
      if [[ "$c" == "'" ]]; then
        q=""
        ansi=0
        i=$((i + 1))
        continue
      fi
      chunk="${s:i+1:2048}"
      if ((ansi)); then
        # shellcheck disable=SC2295 # false-positive: the expansion is a pattern
        skip="${chunk%%$p_ansi}"
      else
        skip="${chunk%%\'*}"
      fi
      i=$((i + 1 + ${#skip}))
      continue
    fi
    if [[ "$c" == '\' ]]; then
      if [[ "$q" == '"' ]]; then
        nx="${s:i+1:1}"
        case "$nx" in
          '"' | '$' | '`' | '\') i=$((i + 2)) ;;
          *) i=$((i + 1)) ;;
        esac
      else
        i=$((i + 2))
      fi
      continue
    fi
    case "$c" in
      '"')
        if [[ "$q" == '"' ]]; then q=""; else q='"'; fi
        ;;
      "'")
        if [[ "$q" != '"' ]]; then
          q="'"
          ((i > 0)) && [[ "${s:i-1:1}" == '$' ]] && ansi=1
        fi
        ;;
      '$')
        if [[ "${s:i+1:1}" == '(' ]]; then
          if [[ "${s:i+2:1}" == '(' ]]; then
            i=$((i + 1))
            continue
          fi
          sd=$((sd + 1))
          ((sd > MAX_SUBST_DEPTH)) && rdt_block "nesting-too-deep"
          st_kind[pd]=1
          st_start[pd]=$((i + 2))
          st_q[pd]="$q"
          pd=$((pd + 1))
          q=""
          i=$((i + 2))
          continue
        fi
        ;;
      '(')
        if [[ "$q" != '"' ]]; then
          st_kind[pd]=0
          st_start[pd]=-1
          st_q[pd]="$q"
          pd=$((pd + 1))
        fi
        ;;
      ')')
        if [[ "$q" != '"' ]] && ((pd > 0)) && ((st_kind[pd - 1] != 2)); then
          pd=$((pd - 1))
          q="${st_q[pd]}"
          if ((st_kind[pd] == 1)); then
            sd=$((sd - 1))
            st=${st_start[pd]}
            rdt_scan_body "${s:st:i-st}"
          fi
        fi
        ;;
      '`')
        if ((pd > 0)) && ((st_kind[pd - 1] == 2)); then
          pd=$((pd - 1))
          q="${st_q[pd]}"
          sd=$((sd - 1))
          st=${st_start[pd]}
          rdt_scan_body "${s:st:i-st}"
        else
          sd=$((sd + 1))
          ((sd > MAX_SUBST_DEPTH)) && rdt_block "nesting-too-deep"
          st_kind[pd]=2
          st_start[pd]=$((i + 1))
          st_q[pd]="$q"
          pd=$((pd + 1))
          q=""
        fi
        ;;
      *)
        chunk="${s:i+1:2048}"
        if [[ "$q" == '"' ]]; then
          # shellcheck disable=SC2295 # false-positive: the expansion is a pattern
          skip="${chunk%%$p_dq}"
        else
          # shellcheck disable=SC2295 # false-positive: the expansion is a pattern
          skip="${chunk%%$p_unq}"
        fi
        i=$((i + ${#skip}))
        ;;
    esac
    i=$((i + 1))
  done
  for ((k = 0; k < pd; k++)); do
    ((st_kind[k] == 0)) && continue
    st=${st_start[k]}
    rdt_scan_body "${s:st}"
  done
}
