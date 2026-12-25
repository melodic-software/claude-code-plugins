# shellcheck shell=bash

[[ -n "${_RDT_MOD_BASH_SUBST_LOADED:-}" ]] && return 0
_RDT_MOD_BASH_SUBST_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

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
  local r hd has=0 dec
  local -a progs=()
  rdt_stdin_redir
  r=$RDT_IN_R hd=$RDT_IN_HD
  if ((r >= 0)); then
    case "${HOOK_SEG_REDIR_OP[r]}" in
      '<<' | '<<-') [[ -n "${rdt_hd_at-}" ]] && rdt_hd_prog "$((rdt_hd_at + hd))" "${HOOK_SEG_REDIR_TARGET[r]-}" sh ;;
      '<<<')
        progs=("t${HOOK_SEG_REDIR_TARGET[r]-}")
        ;;
      *) ;;
    esac
  else
    case "${rdt_text_feed:-}" in
      [et]*) progs=("$rdt_text_feed") ;;
      p*)
        w="${rdt_text_feed#*:}"
        c="${rdt_text_feed%%:*}"
        progs=("${w:0:${c:1}}" "${w:${c:1}}")
        ;;
      h*)
        w="${rdt_text_feed:1}"
        rdt_hd_prog "${w%%:*}" "${w#*:}" sh
        ;;
      i*)
        q0=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
        rdt_printed_judge "${rdt_text_feed:1:2}" "${rdt_text_feed:3}"
        HOOK_SEG_WORD_QUOTED=(${q0[@]+"${q0[@]}"})
        ;;
      j*)
        w="${rdt_text_feed:3}"
        rdt_hd_prog "${w%%:*}" "${w#*:}" "${rdt_text_feed:1:2}+"
        ;;
      x) rdt_block "eval-too-long" ;;
      *) ;;
    esac
  fi
  has=${#progs[@]}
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
  for w in ${progs[@]+"${progs[@]}"}; do
    dec=0
    [[ "$w" == e* ]] && dec=1
    rdt_shell_prog "${w:1}" "$dec"
  done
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

# shellcheck disable=SC2034 # false-positive: rdt_hd_lang and rdt_hd_st belong to rdt_parse in bash-segment.sh
rdt_hd_prog() {
  rdt_hd_lang[$1]="$3"
  rdt_hd_st[$1]="${#RDT_ORIGINS[@]} $rdt_cd_unknown $rdt_cd_refuse $2"
}

# shellcheck disable=SC2034 # false-positive: the shell reads its program with none of the caller's variables, so these empty the table printed-shell.sh reads
rdt_shell_prog() {
  local -a PRINTED_NAMES=() PRINTED_VALUES=()
  local rdt_text_feed="" rdt_seg_feed=none rdt_dec_feed=0 t="$1" d
  local HOOK_BPS_SPAN="$RDT_BPS_SPAN"
  rdt_charge_scan "$t"
  rdt_scan_substitutions "$t" nested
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
  if [[ "${rdt_span_gate:-}" == word ]]; then
    rdt_span_prose "$b" && return 0
    if [[ "${2:-}" == tick ]] && ((++RDT_SPANS <= RDT_MAX_SPANS)) && hook::_c_locale rdt_prog_inert; then
      local HOOK_BPS_MEMO=1
      rdt_span_unparsable "$b" && return 0
    fi
  fi
  local rdt_span_gate=
  rdt_charge_scan "$b" bodies-too-long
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

# shellcheck disable=SC2034,SC2154 # false-positive: hook::_bps_shfmt_to fills out and sets HOOK_BPS_FAIL
rdt_span_unparsable() {
  local out l rdt_span_gate=
  hook::_bps_shfmt_to out "$1" && return 1
  [[ "$HOOK_BPS_FAIL" == "shfmt rejects it as bash:"* ]] || return 1
  [[ "$1" == *$'\n'* ]] || return 0
  while IFS= read -r l; do
    rdt_names_deleter "${l,,}" || continue
    ((++RDT_SPAN_LINES <= RDT_MAX_SPAN_LINES)) || return 1
    if hook::_bps_shfmt_to out "$l"; then
      rdt_charge_scan "$l" bodies-too-long
      rdt_parse "$l"
    elif [[ "$HOOK_BPS_FAIL" != "shfmt rejects it as bash:"* ]]; then
      return 1
    fi
  done <<<"$1"
  return 0
}

RDT_MAX_SPAN_LINES=32
RDT_SPAN_LINES=0
RDT_MAX_SPANS=32
RDT_SPANS=0
RDT_PY_MODS='(os|os\.path|sys|re|json|pathlib|textwrap|string|datetime|time|math|collections|itertools|functools|shutil|tempfile|glob|fnmatch|csv|io|difflib|hashlib|copy|enum|random|statistics|decimal|fractions|html|urllib\.parse|base64|struct|unicodedata|tomllib|argparse|pprint)'
RDT_PY_REACH='(^|[^A-Za-z0-9_])_*(system|popen|exec|eval|compile|spawn|posix_spawn|fork|startfile|breakpoint|getattr|setattr|globals|locals|vars|modules|builtins|importlib|inspect|operator|attrgetter|methodcaller|ctypes|subprocess|pty|asyncio|FunctionType|Formatter|getframe|current_frames|[a-z]+_frame|f_builtins|f_globals|f_locals)[A-Za-z0-9_]*'
RDT_JS_MODS='(node:)?(fs|fs/promises|path|os|util|url|assert|crypto|querystring|buffer|zlib)'
RDT_JS_REACH='(^|[^A-Za-z0-9_$])_*(eval|Function|AsyncFunction|GeneratorFunction|constructor|child_process|exec|spawn|fork|vm|module|mainModule|binding|process|createRequire|worker_threads|Worker|cluster|global|globalThis|Reflect|Proxy|WebAssembly|getOwn[A-Za-z]*|getPrototypeOf|prototype|__[a-z]+)[A-Za-z0-9_]*'
RDT_JS_COMPUTED='([]A-Za-z0-9_$)}"'\''`.][[:space:]]*\[[[:space:]]*([^0-9[:space:]]|[0-9]+[^]0-9]))|(\][[:space:]]*:)|([{,][[:space:]]*\[)|\\[ux]'

rdt_prog_inert() {
  [[ -z "$rdt_prog_ok" ]] || return "$rdt_prog_ok"
  rdt_prog_ok=1
  local t="$rdt_prog" l seg name m q
  for q in $'\xe2\x80' $'\xe2\x86' $'\xe2\x9c'; do t="${t//"$q"[$'\x80'-$'\xbf']/ }"; done
  [[ "$t" != *[$'\x80'-$'\xff']* ]] || return 1
  if [[ "$rdt_prog_lang" == py ]]; then
    name='[A-Za-z_][A-Za-z0-9_]*'
    local imp="^[[:space:]]*import[[:space:]]+$RDT_PY_MODS([[:space:]]+as[[:space:]]+$name)?([[:space:]]*,[[:space:]]*$RDT_PY_MODS([[:space:]]+as[[:space:]]+$name)?)*[[:space:]]*(#.*)?\$"
    local from="^[[:space:]]*from[[:space:]]+${RDT_PY_MODS}[[:space:]]+import[[:space:]]+[A-Za-z0-9_,*([:space:])]*(#.*)?\$"
    [[ ! "$t" =~ \\$'\n'[[:space:]]*import ]] || return 1
    while IFS= read -r l; do
      while IFS= read -r seg; do
        [[ "$seg" =~ (^|[^A-Za-z0-9_])import([^A-Za-z0-9_]|$) ]] || continue
        [[ "$seg" =~ $imp || "$seg" =~ $from ]] || return 1
      done <<<"${l//;/$'\n'}"
    done <<<"$t"
    for q in __name__ __main__ __file__ 're.compile('; do t="${t//"$q"/ }"; done
    [[ "$t" != *__* && ! "$t" =~ $RDT_PY_REACH ]] || return 1
  else
    for q in stdout stderr stdin argv env exit exitCode cwd platform; do t="${t//process.$q/x }"; done
    m="(require[[:space:]]*\\([[:space:]]*(\"$RDT_JS_MODS\"|'$RDT_JS_MODS')[[:space:]]*\\))|(^|[[:space:]])import[[:space:]][^\"'\`();]*from[[:space:]]*(\"$RDT_JS_MODS\"|'$RDT_JS_MODS')"
    while [[ "$t" =~ $m ]]; do t="${t/"${BASH_REMATCH[0]}"/x }"; done
    [[ ! "$t" =~ (^|[^A-Za-z0-9_$])(require|import)([^A-Za-z0-9_$]|$) ]] || return 1
    [[ ! "$t" =~ $RDT_JS_REACH && ! "$t" =~ $RDT_JS_COMPUTED ]] || return 1
  fi
  rdt_prog_ok=0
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
  RDT_HD_INTERP="$w0"
}

rdt_scan_gated() {
  local rdt_span_gate=word rdt_prog="$1" rdt_prog_lang=py rdt_prog_ok=""
  (($2 == 2)) && rdt_prog_lang=js
  rdt_scan_substitutions "$1" nested
}

# shellcheck disable=SC1003 # false-positive: '\' compares a literal backslash char, not a quote escape
rdt_scan_substitutions() {
  local s="$1" q="" c nx
  [[ "$s" == *'$('* || "$s" == *'`'* || "$s" == *'<<'* ]] || return 0
  local -i len=${#s} i=0 pd=0 sd=0 k st ansi=0 hok hs hq hi hlit
  local -a st_start=() st_q=() st_kind=() hd_delim=() hd_strip=() hd_quoted=() hd_sfx=() hd_interp=()
  local hd line lc body pre hfull nested="${2:-}" chunk skip
  local hd_word_re="^('[A-Za-z0-9_]+'|\"[A-Za-z0-9_]+\"|\\\\[A-Za-z0-9_]+)$"
  local -i hstart hend hcmt=-1
  local -a hd_body=()
  local p_unq=$'[\n<\\\\#"\'$()`]*' p_dq=$'[\\\\"$`]*' p_ansi=$'[\'\\\\]*'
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
      [[ "${s:i}" == *[![:space:]]* ]] && hd_quoted=()
      for ((k = 0; k < ${#hd_body[@]}; k++)); do
        if ((${hd_quoted[k]:-0})); then
          :
        elif ((${hd_interp[k]:-0})); then
          rdt_scan_gated "${hd_body[k]}" "${hd_interp[k]}"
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
        hlit=0 hi=0
        [[ -z "$nested" && hcmt -lt 0 && pd -eq 0 && "${s:hstart:i-hstart}" =~ $hd_word_re ]] && hlit=1
        ((hlit)) && [[ "$pre" == "$hfull" ]] && rdt_hd_plain "$pre" && rdt_hd_reader "$pre" || hq=0
        if ((hlit)) && rdt_hd_interp "$hfull"; then
          hi=1
          [[ "$RDT_HD_INTERP" == node* ]] && hi=2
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
          rdt_scan_body "${s:st:i-st}" tick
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
    if ((st_kind[k] == 2)); then rdt_scan_body "${s:st}" tick; else rdt_scan_body "${s:st}"; fi
  done
}
