# shellcheck shell=bash

[[ -n "${_RDT_MOD_BASH_SUBST_LOADED:-}" ]] && return 0
_RDT_MOD_BASH_SUBST_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

# shellcheck disable=SC2034,SC2154  # words and n come from rdt_check_segment; rdt_sink belongs to rdt_parse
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
    # shellcheck disable=SC2016  # a literal `$(` and backtick, not an expansion
    case "${HOOK_SEG_REDIR_TARGET[c]}" in
      *'$('* | *'`'*) herestr+=("${HOOK_SEG_REDIR_TARGET[c]}") ;;
      *) ;;
    esac
  done
  ((${#herestr[@]} || has)) || return 0
  q0=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
  for w in ${herestr[@]+"${herestr[@]}"}; do
    rdt_scanned=$((rdt_scanned + ${#w}))
    ((rdt_scanned > MAX_COMMAND_LEN)) && rdt_block "eval-too-long"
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

# shellcheck disable=SC2034  # rdt_hd_lang and rdt_hd_st belong to rdt_parse in bash-segment.sh
rdt_hd_prog() {
  rdt_hd_lang[$1]="$3"
  rdt_hd_st[$1]="${#RDT_ORIGINS[@]} $rdt_cd_unknown $rdt_cd_refuse $2"
}

# shellcheck disable=SC2034  # rdt_seg_feed is read by rdt_parse in bash-segment.sh
rdt_shell_prog() {
  local rdt_text_feed="" rdt_seg_feed=none rdt_dec_feed=0 t="$1" d
  # shellcheck disable=SC2034  # read by hook::_bps_refuse through dynamic scope
  local HOOK_BPS_SPAN="$RDT_BPS_SPAN"
  rdt_scanned=$((rdt_scanned + ${#t}))
  ((rdt_scanned > MAX_COMMAND_LEN)) && rdt_block "eval-too-long"
  rdt_scan_substitutions "$t" nested
  rdt_parse "$t"
  if (($2)) && [[ "$t" == *\\* ]]; then
    printf -v d '%b' "$t"
    [[ "$d" == "$t" ]] || rdt_shell_prog "$d" 0
  fi
  return 0
}

# shellcheck disable=SC2034  # rdt_seg_feed, rdt_dec_feed, and rdt_text_feed are read by rdt_parse in bash-segment.sh
rdt_scan_body() {
  local b="$1" rdt_seg_feed=open rdt_dec_feed=0 rdt_text_feed=""
  [[ -n "$b" ]] || return 0
  # shellcheck disable=SC2034  # read by hook::_bps_refuse through dynamic scope
  local HOOK_BPS_SPAN="$RDT_BPS_SPAN"
  case "${b,,}" in
    *rm* | *-delete* | *.delete* | *unlink* | *rsync* | *robocopy* | *worktree* | *remove* | *mv* | *truncate* | \
      *shred* | *of=* | *base64* | *base32* | *basenc* | *xxd* | *cmd*rd*) ;;
    *) return 0 ;;
  esac
  [[ "${rdt_span_gate:-}" == word ]] && rdt_span_prose "$b" && return 0
  local rdt_span_gate=
  rdt_scanned=$((rdt_scanned + ${#b}))
  ((rdt_scanned > MAX_COMMAND_LEN)) && rdt_block "bodies-too-long"
  rdt_parse "$b"
}

rdt_span_prose() {
  local lb="${1,,}" st
  local meta_re='[]$|<>{}[*?~!@^]' esc_re='\\([^ntr]|$|.[a-z0-9_])'
  local word_re='(^|[^a-z0-9_])(rm|unlink|rsync|robocopy|worktree|remove|mv|truncate|shred|delete|base64|base32|basenc|xxd|cmd|(sh|bash|zsh|dash|ksh|mksh|eval|source|python|pypy|py|node|nodejs|perl|ruby|php|lua|deno|bun|tclsh|awk|gawk|mawk|nawk|osascript|pwsh|powershell)[0-9.]*([^a-z0-9_]|$))|of='
  [[ "$lb" =~ $meta_re || "$lb" =~ $esc_re ]] && return 1
  st="${lb//[\'\"\`\\]/}"
  [[ "$lb"$'\n'"$st"$'\n'"${st//[$'\n\r']/}" =~ $word_re ]] && return 1
  return 0
}

rdt_hd_plain() {
  case "$1" in
    *[\;\&\|\(\)\`\$\<\>]*) return 1 ;; # portability-ok: a bash case-pattern bracket of escaped operators, not a GNU grep word boundary
    *) return 0 ;;
  esac
}

rdt_hd_reader() {
  local -a hr_words
  local -i j
  read -r -a hr_words <<<"$1"
  case "${hr_words[0]:-}" in
    cat | wc | grep | head | tail) return 0 ;;
    gh)
      case "${hr_words[1]:-}" in
        pr | issue | api | release) return 0 ;;
        *) return 1 ;;
      esac
      ;;
    git)
      [[ "$1" == *[\'\"\\]* ]] && return 1
      case "${hr_words[1]:-}" in
        commit | tag)
          for ((j = 2; j + 1 < ${#hr_words[@]}; j++)); do
            [[ "${hr_words[j]}" == -- ]] && return 1
            [[ "${hr_words[j]}" == -F && "${hr_words[j + 1]}" == - ]] && return 0
          done
          return 1
          ;;
        *) return 1 ;;
      esac
      ;;
    *) return 1 ;;
  esac
}

rdt_hd_interp() {
  local t="$1" stmt before bq w0
  local rebind_re='(^|[^A-Za-z0-9_])(hash|exec)([^A-Za-z0-9_]|$)'
  stmt="${t##*$'\n'}"
  stmt="${stmt##*[;&|]}"
  before="${t:0:${#t}-${#stmt}}"
  if [[ "$stmt" =~ ^[[:blank:]]*(python|python3|python3\.[0-9]+)([[:blank:]]+-[BEIOPqRsSuv]+)*([[:blank:]]+-)?[[:blank:]]*$ ]] ||
    [[ "$stmt" =~ ^[[:blank:]]*(node|nodejs)([[:blank:]]+-)?[[:blank:]]*$ ]]; then
    w0="${BASH_REMATCH[1]}"
  else
    return 1
  fi
  [[ "$before" == *[\\\<\>\{\}\(\)]* ]] && return 1 # portability-ok: a bash case-pattern bracket of escaped characters, not a GNU grep word boundary
  bq="${before//\$[\'\"]/}"
  bq="$before"$'\n'"${bq//[\'\"\`]/}"
  [[ "$bq" == *PATH* || "$bq" == *"$w0"* ]] && return 1
  [[ "$bq" =~ $rebind_re || "$bq" =~ $RDT_LIT_RESERVED_RE || "$bq" =~ $RDT_LIT_FORBID_RE ]] && return 1
  return 0
}

rdt_scan_gated() {
  local rdt_span_gate=word
  rdt_scan_substitutions "$1" nested
}

# shellcheck disable=SC1003  # '\' compares a literal backslash char, not a quote escape
rdt_scan_substitutions() {
  local s="$1" q="" c nx
  # shellcheck disable=SC2016  # literal $( and backtick check
  [[ "$s" == *'$('* || "$s" == *'`'* || "$s" == *'<<'* ]] || return 0
  local -i len=${#s} i=0 pd=0 sd=0 k st ansi=0 hok hs hq hi
  local -a st_start=() st_q=() st_kind=() hd_delim=() hd_strip=() hd_quoted=() hd_sfx=() hd_interp=()
  local hd line lc body pre hfull nested="${2:-}" rest skip
  local nl=$'\n' bs='\\'
  # shellcheck disable=SC2016  # literal pattern characters inside bracket expressions
  local pat_dq="[\"\$\`$bs]" pat_sq="['$bs]" pat_unq="[\"'()\$\`<#$nl$bs]"
  local hd_word_re="^('[A-Za-z0-9_]+'|\"[A-Za-z0-9_]+\"|\\\\[A-Za-z0-9_]+)$"
  local -i hstart hend hcmt=-1
  local -a hd_body=()
  while ((i < len)); do
    c="${s:i:1}"
    if [[ -z "$q" && "$c" == $'\n' ]] && ((${#hd_delim[@]})); then
      for ((k = 0; k < ${#hd_delim[@]}; k++)); do
        hend=$i
        ((hcmt >= hd_sfx[k])) && hend=$hcmt
        rdt_hd_plain "${s:hd_sfx[k]:hend-hd_sfx[k]}" || hd_quoted[k]=0
        [[ "${s:hd_sfx[k]:hend-hd_sfx[k]}" == *[![:space:]]* ]] && hd_interp[k]=0
      done
      i=$((i + 1))
      hd_body=()
      for ((k = 0; k < ${#hd_delim[@]}; k++)); do
        body=""
        while ((i < len)); do
          line="${s:i}"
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
      [[ "${s:i}" == *[![:space:]]* ]] && hd_quoted=()
      for ((k = 0; k < ${#hd_body[@]}; k++)); do
        if ((${hd_quoted[k]:-0})); then
          :
        elif ((${hd_interp[k]:-0})); then
          rdt_scan_gated "${hd_body[k]}"
        else
          rdt_scan_substitutions "${hd_body[k]}" nested
        fi
      done
      hd_delim=()
      hd_strip=()
      hd_quoted=()
      hd_sfx=()
      hd_interp=()
      hcmt=-1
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
        hfull="${s:0:i}"
        pre="${hfull##*$'\n'}"
        i=$((i + 2))
        hs=0
        hq=0
        hd=""
        if [[ "${s:i:1}" == '-' ]]; then
          hs=1
          i=$((i + 1))
        fi
        while [[ "${s:i:1}" == ' ' || "${s:i:1}" == $'\t' ]]; do i=$((i + 1)); done
        hstart=$i
        while ((i < len)); do
          c="${s:i:1}"
          case "$c" in
            ' ' | $'\t' | $'\n' | ';' | '&' | '|' | '<' | '>' | '(' | ')' | '`') break ;;
            "'" | '"')
              hq=1
              i=$((i + 1))
              while ((i < len)) && [[ "${s:i:1}" != "$c" ]]; do
                hd+="${s:i:1}"
                i=$((i + 1))
              done
              i=$((i + 1))
              ;;
            '\')
              hq=1
              hd+="${s:i+1:1}"
              i=$((i + 2))
              ;;
            *)
              hd+="$c"
              i=$((i + 1))
              ;;
          esac
        done
        if ! [[ -z "$nested" && hcmt -lt 0 && "$pre" == "$hfull" && "${s:hstart:i-hstart}" =~ $hd_word_re ]] ||
          ! { ((pd == 0)) && rdt_hd_plain "$pre" && rdt_hd_reader "$pre"; }; then
          hq=0
        fi
        hi=0
        if [[ -z "$nested" && hcmt -lt 0 && "${s:hstart:i-hstart}" =~ $hd_word_re ]] &&
          ((pd == 0)) && rdt_hd_interp "$hfull"; then
          hi=1
        fi
        hd_delim+=("$hd")
        hd_strip+=("$hs")
        hd_quoted+=("$hq")
        hd_sfx+=("$i")
        hd_interp+=("$hi")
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
      rest="${s:i+1}"
      if ((ansi)); then
        # shellcheck disable=SC2295  # pat_sq is an intentional bracket glob pattern
        skip="${rest%%$pat_sq*}"
      else
        skip="${rest%%\'*}"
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
    if [[ -z "$q" ]]; then
      if [[ "$c" == '#' ]] && ((hcmt < 0)) &&
        { ((i == 0)) || [[ "${s:i-1:1}" == [[:space:]\;\&\|\(\)] ]]; }; then
        hcmt=$i
      elif [[ "$c" == $'\n' ]]; then
        hcmt=-1
      fi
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
        rest="${s:i+1}"
        if [[ "$q" == '"' ]]; then
          # shellcheck disable=SC2295  # pat_dq is an intentional bracket glob pattern
          skip="${rest%%$pat_dq*}"
        else
          # shellcheck disable=SC2295  # pat_unq is an intentional bracket glob pattern
          skip="${rest%%$pat_unq*}"
        fi
        i=$((i + 1 + ${#skip}))
        continue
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
