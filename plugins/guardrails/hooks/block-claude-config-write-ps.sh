# shellcheck shell=bash disable=SC2034,SC2004,SC2154  # the BCCW_* globals are declared and read in block-claude-config-write.sh

bccw::ps_split_to() {
  local -n __st="$1"
  local s="$2" out="" c q="" nx grp=""
  local -i i=0 len=${#s} depth=0
  __st=()
  while ((i < len)); do
    c="${s:i:1}"
    nx="${s:i+1:1}"
    if [[ -n "$q" ]]; then
      out+="$c"
      ((depth)) && grp+="$c"
      if [[ "$q" == '"' && "$c" == '`' ]]; then
        out+="$nx"
        ((depth)) && grp+="$nx"
        i+=2
        continue
      fi
      [[ "$c" == "$q" ]] && q=""
      i+=1
      continue
    fi
    case "$c" in
      "'" | '"')
        q="$c"
        out+="$c"
        ((depth)) && grp+="$c"
        ;;
      '`')
        out+="$c$nx"
        ((depth)) && grp+="$c$nx"
        i+=1
        ;;
      '(')
        ((depth)) && grp+="$c"
        depth+=1
        out+="$c"
        ;;
      ')')
        ((depth)) && depth=$((depth - 1))
        if ((depth == 0)); then
          [[ -n "$grp" ]] && BCCW_PQ+=("$grp")
          grp=""
        else
          grp+="$c"
        fi
        out+="$c"
        ;;
      ';' | '|' | '&' | $'\n' | '{' | '}')
        if ((depth)); then
          grp+="$c"
          out+="$c"
        else
          __st+=("$out")
          out=""
        fi
        ;;
      *)
        out+="$c"
        ((depth)) && grp+="$c"
        ;;
    esac
    i+=1
  done
  __st+=("$out")
}

bccw::ps_tokens_to() {
  local -n __tk="$1"
  local s="$2" tok="" c q="" nx
  local -i i=0 len=${#s} depth=0 have=0
  __tk=()
  while ((i < len)); do
    c="${s:i:1}"
    nx="${s:i+1:1}"
    if [[ -n "$q" ]]; then
      if [[ "$q" == '"' && "$c" == '`' ]]; then
        tok+="$nx"
        i+=2
        continue
      fi
      if [[ "$c" == "$q" ]]; then
        if [[ "$nx" == "$q" ]]; then
          tok+="$c"
          i+=2
          continue
        fi
        q=""
      else
        tok+="$c"
      fi
      i+=1
      continue
    fi
    if ((depth)); then
      tok+="$c"
      [[ "$c" == '(' ]] && depth+=1
      [[ "$c" == ')' ]] && depth=$((depth - 1))
      i+=1
      continue
    fi
    case "$c" in
      "'" | '"')
        q="$c"
        have=1
        ;;
      '`')
        tok+="$nx"
        have=1
        i+=1
        ;;
      '(')
        tok+="$c"
        have=1
        depth+=1
        ;;
      '>')
        if ((have)) && [[ "$tok" =~ ^[0-9*]$ ]]; then tok="" have=0; fi
        ((have)) && __tk+=("$tok")
        tok="" have=0
        [[ "$nx" == '>' ]] && i+=1
        __tk+=($'\x01>')
        ;;
      ' ' | $'\t' | $'\r')
        ((have)) && __tk+=("$tok")
        tok="" have=0
        ;;
      *)
        tok+="$c"
        have=1
        ;;
    esac
    i+=1
  done
  ((have)) && __tk+=("$tok")
}

bccw::ps_args() {
  local w name val
  local -a a=("$@")
  local -i i n=$# attached
  BCCW_PS_PATH=()
  BCCW_PS_POS=()
  BCCW_PS_DEST=""
  BCCW_PS_NAME=""
  BCCW_PS_CMD=""
  BCCW_PS_TARGET=""
  BCCW_PS_TYPE=""
  BCCW_PS_REC=0
  for ((i = 0; i < n; i++)); do
    w="${a[i]}"
    if [[ ! "$w" =~ ^-[A-Za-z] ]]; then
      BCCW_PS_POS+=("$w")
      continue
    fi
    name="${w,,}"
    val=""
    attached=0
    if [[ "$name" == *:* ]]; then
      val="${w#*:}"
      name="${name%%:*}"
      attached=1
    fi
    case "$name" in
      -path | -pa | -pat | -literalpath | -li* | -lp | -pspath | -filepath | -filep* | -fullname | -destination | -des* | \
        -name | -n | -na* | -newname | -ne* | -command | -com* | \
        -value | -va* | -encoding | -en* | -itemtype | -it* | -type | -ty* | -inputobject | -inp* | -filter | -filt* | \
        -include | -inc* | -exclude | -exc* | -delimiter | -deli* | -credential | -cr* | -stream | -st* | -width | -wi* | \
        -erroraction | -ea | -warningaction | -wa | -outvariable | -ov | -errorvariable | -ev | -target | -ta*)
        if ((! attached)); then
          val="${a[i + 1]-}"
          i+=1
        fi
        case "$name" in
          -path | -pa | -pat | -literalpath | -li* | -lp | -pspath | -filepath | -filep* | -fullname) BCCW_PS_PATH+=("$val") ;;
          -destination | -des*) BCCW_PS_DEST="$val" ;;
          -name | -n | -na* | -newname | -ne*) BCCW_PS_NAME="$val" ;;
          -command | -com*) BCCW_PS_CMD="$val" ;;
          -target | -ta* | -value | -va*) BCCW_PS_TARGET="$val" ;;
          -itemtype | -it* | -type | -ty*) BCCW_PS_TYPE="${val,,}" ;;
          *) ;;
        esac
        ;;
      -recurse | -r | -re | -rec*) BCCW_PS_REC=1 ;;
      *) ;;
    esac
  done
}

bccw::ps_copy() {
  local verb="$1" dest s base src
  shift
  bccw::ps_args "$@"
  local -a srcs=(${BCCW_PS_PATH[@]+"${BCCW_PS_PATH[@]}"})
  local -a pos=(${BCCW_PS_POS[@]+"${BCCW_PS_POS[@]}"})
  dest="$BCCW_PS_DEST"
  if [[ "$verb" == rename ]]; then
    ((${#srcs[@]})) || { ((${#pos[@]})) && srcs=("${pos[0]}") && pos=("${pos[@]:1}"); }
    ((${#srcs[@]})) || return 0
    src="${srcs[0]}"
    bccw::check_target "$src" r
    base="${BCCW_PS_NAME:-${pos[0]-}}"
    [[ -n "$base" ]] || return 0
    src="${src//\\//}"
    [[ "$src" == */* ]] && base="${src%/*}/$base"
    bccw::check_target "$base" w
    return 0
  fi
  if [[ -z "$dest" ]]; then
    if ((${#srcs[@]})); then
      dest="${pos[0]-}"
    elif ((${#pos[@]} >= 2)); then
      dest="${pos[1]}"
      srcs=("${pos[0]}")
    fi
  elif ((${#srcs[@]} == 0 && ${#pos[@]})); then
    srcs=("${pos[0]}")
  fi
  [[ "$verb" == move ]] && for s in ${srcs[@]+"${srcs[@]}"}; do bccw::check_target "$s" r; done
  [[ -n "$dest" ]] || return 0
  bccw::check_target "$dest" w
  for s in ${srcs[@]+"${srcs[@]}"}; do
    base="${s//\\//}"
    base="${base%/}"
    base="${base##*/}"
    if [[ "$base" == . || "$base" == *'*'* ]]; then
      [[ "$verb" == move || $BCCW_PS_REC == 1 ]] && bccw::check_target "$dest" r
    elif [[ "$verb" == move || $BCCW_PS_REC == 1 ]]; then
      bccw::check_target "${dest%/}/$base" r
    else
      bccw::check_target "${dest%/}/$base" w
    fi
  done
}

bccw::ps_statement() {
  [[ -z "$BCCW_HIT" ]] || return 0
  local -a raw=() t=()
  local -i i
  local v p
  bccw::ps_tokens_to raw "$1"
  for ((i = 0; i < ${#raw[@]}; i++)); do
    if [[ "${raw[i]}" == $'\x01>' ]]; then
      p="${raw[i + 1]-}"
      [[ -n "$p" && "$p" != '&'* ]] && bccw::check_target "$p" w
      i+=1
      continue
    fi
    t+=("${raw[i]}")
  done
  ((${#t[@]})) || return 0
  if ((${#t[@]} >= 3)) && [[ "${t[1]}" == = && "${t[0]}" =~ ^\$\{?([A-Za-z_][A-Za-z0-9_:]*)\}?$ ]]; then
    BCCW_VARS[${BASH_REMATCH[1],,}]="${t[*]:2}"
    return 0
  fi
  [[ "${t[0]}" == '.' ]] && t=("${t[@]:1}")
  ((${#t[@]})) || return 0
  v="${t[0]//\\//}"
  v="${v##*/}"
  v="${v,,}"
  v="${v%.exe}"
  local -a rest=("${t[@]:1}")
  case "$v" in
    set-content | sc | add-content | ac | clear-content | clc | out-file | tee-object | tee | export-csv | epcsv | export-clixml)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      if ((${#BCCW_PS_PATH[@]})); then
        for p in "${BCCW_PS_PATH[@]}"; do bccw::check_target "$p" w; done
      elif ((${#BCCW_PS_POS[@]})); then
        bccw::check_target "${BCCW_PS_POS[0]}" w
      fi
      ;;
    new-item | ni | mkdir | md)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      p="${BCCW_PS_PATH[0]-${BCCW_PS_POS[0]-}}"
      if [[ -n "$BCCW_PS_NAME" ]]; then
        bccw::check_target "${p:-.}/$BCCW_PS_NAME" w
      elif [[ -n "$p" ]]; then
        bccw::check_target "$p" w
      fi
      if [[ "$BCCW_PS_TYPE" == sym* || "$BCCW_PS_TYPE" == hard* || "$BCCW_PS_TYPE" == junc* ]] && [[ -n "$BCCW_PS_TARGET" ]]; then
        bccw::check_target "$BCCW_PS_TARGET" r
      fi
      ;;
    remove-item | ri | rm | del | erase | rd | rmdir)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      for p in ${BCCW_PS_PATH[@]+"${BCCW_PS_PATH[@]}"} ${BCCW_PS_POS[@]+"${BCCW_PS_POS[@]}"}; do
        bccw::check_target "$p" r
      done
      ;;
    copy-item | copy | cpi | cp) bccw::ps_copy copy ${rest[@]+"${rest[@]}"} ;;
    move-item | move | mi | mv) bccw::ps_copy move ${rest[@]+"${rest[@]}"} ;;
    rename-item | rni | ren) bccw::ps_copy rename ${rest[@]+"${rest[@]}"} ;;
    set-location | sl | cd | chdir)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      bccw::cd "${BCCW_PS_PATH[0]-${BCCW_PS_POS[0]-}}"
      ;;
    push-location | pushd)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      bccw::pushd "${BCCW_PS_PATH[0]-${BCCW_PS_POS[0]-}}"
      ;;
    pop-location | popd) bccw::popd ;;
    invoke-expression | iex)
      bccw::ps_args ${rest[@]+"${rest[@]}"}
      BCCW_PQ+=("${BCCW_PS_CMD:-${BCCW_PS_POS[*]-}}")
      ;;
    *)
      if [[ "${1,,}" == *']::'* || "${1,,}" == *new-object* ]]; then
        bccw::textcheck "$1" && bccw::hit "a .NET file call"
      else
        bccw::check_words "${t[@]}"
      fi
      ;;
  esac
  return 0
}

bccw::ps_run() {
  local -a st=()
  local s
  bccw::ps_split_to st "${1//$'\r'/}"
  for s in ${st[@]+"${st[@]}"}; do
    [[ -n "${s//[[:space:]]/}" ]] || continue
    bccw::ps_statement "$s"
  done
}
