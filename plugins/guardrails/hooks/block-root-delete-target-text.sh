# shellcheck shell=bash

[[ -n "${_RDT_MOD_TEXT_LOADED:-}" ]] && return 0
_RDT_MOD_TEXT_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70
# shellcheck source=quoted-text.sh
source "$_RDT_DIR/quoted-text.sh" || exit 70
[[ -v HOOK_SEG_WORD_QUOTED ]] || HOOK_SEG_WORD_QUOTED=()

RDT_TX_MAX_LINES=256
# shellcheck disable=SC2016 # false-positive: the pattern matches a literal $HOME
RDT_TX_HOME='(~|\$HOME|\$\{HOME\})'
RDT_TX_TOP="^($RDT_TX_HOME(/\\*?)?|/+\\*?|/+(etc|usr|bin|sbin|lib|lib64|var|opt|home|root|boot|dev|proc|sys|srv|mnt|media|run|private|users|system|library|applications)(/\\*?)?|[a-z]:/*\\*?)\$"

# shellcheck disable=SC2034 # false-positive: rdt_ix_soft is read by rdt_block and rdt_ix_unplaceable
rdt_text_bodies() {
  local -i i
  local rdt_ix_soft=1
  for i in "${!QT_TEXT[@]}"; do
    case "${QT_CLASS[i]}" in
      t1) rdt_text_scan "${QT_TEXT[i]}" 1 ;;
      k) rdt_text_lines "${QT_TEXT[i]}" 1 ;;
      t2) rdt_text_scan "${QT_TEXT[i]}" 2 ;;
      pyf | jsf)
        rdt_load_interp
        rdt_ix_code "${QT_CLASS[i]%f}" "${QT_TEXT[i]}"
        ;;
      py2 | js2)
        rdt_text_scan "${QT_TEXT[i]}" 2
        rdt_load_interp
        rdt_ix_code "${QT_CLASS[i]%2}" "${QT_TEXT[i]}"
        ;;
      py | pyx | js | jsx)
        if [[ -z "${rdt_hd_seen[i]:-}" ]]; then
          rdt_load_interp
          rdt_ix_soft=0
          rdt_ix_code "${QT_CLASS[i]%x}" "${QT_TEXT[i]}" 1
          rdt_ix_soft=1
        fi
        ;;
      *) ;;
    esac
  done
}

RDT_TX_NAMES=$'(^|[^A-Za-z0-9_.-])rm([[:space:]]|$)|(^|\n)[[:blank:]]*[@+]*-rm([[:space:]]|$)|-delete'

rdt_text_scan() {
  [[ "${1//[\"\'\\]/}" =~ $RDT_TX_NAMES ]] || return 0
  local rdt_tx_level="$2" rdt_tx_home=1 rdt_tx_depth=$((${rdt_tx_depth:-0} + 1))
  ((rdt_tx_depth <= 8)) || return 0
  [[ ! "$1" =~ (^|[^A-Za-z0-9_])HOME= ]] || rdt_tx_home=0
  hook::bash_parse_segments_shfmt "$1" rdt_text_segment 1 || [[ -n "${3:-}" ]] || rdt_text_lines "$1" "$2"
}

rdt_text_lines() {
  local rdt_tx_level="$2" line
  local -i left=$RDT_TX_MAX_LINES
  while IFS= read -r line; do
    [[ "$line" =~ $RDT_TX_NAMES ]] || continue
    rdt_text_words "$line"
    ((--left > 0)) || return 0
  done <<<"$1"
}

rdt_text_words() {
  local re=$'(^|[;&|{`"\'=:*@+-]|\\$\\()[[:space:]]*((sudo|doas|exec|command|env|timeout|nice|nohup|stdbuf|ionice|then|do|else)[[:space:]]+([^[:space:];&|)}`"\'(:]+[[:space:]]+){0,3}){0,2}(/bin/|/usr/bin/)?rm[[:space:]]+(.*)$'
  local t="${1//\\\"/}" delim rest args
  t="${t//\$\{HOME\}/\$HOME}"
  t="${t//\$\{home\}/\$HOME}"
  local -a words=()
  while [[ "$t" =~ $re ]]; do
    delim="${BASH_REMATCH[1]}"
    rest="${BASH_REMATCH[6]}"
    case "$delim" in
      '"') args="${rest%%[]\;\&\|\)\}\`\"]*}" ;;
      "'") args="${rest%%[]\;\&\|\)\}\`\']*}" ;;
      *) args="${rest%%[]\;\&\|\)\}\`]*}" ;;
    esac
    t="${rest:${#args}}"
    args="${args//[\"\']/}"
    read -r -a words <<<"rm $args"
    rdt_text_segment "${words[@]}"
  done
}

rdt_text_segment() {
  local -a w=("$@") q=(${HOOK_SEG_WORD_QUOTED[@]+"${HOOK_SEG_WORD_QUOTED[@]}"})
  local -i i=0 k n=$# recursive=0
  local name launcher="" mk_re='^[@+-]+((/bin/|/usr/bin/)?(rm|sudo|doas|env|timeout|nice|nohup|stdbuf|ionice|exec|command|find|bash|sh|zsh|dash|ksh|mksh|ash|yash|csh|tcsh|rbash|fish|eval))$'
  ((n == 0)) || [[ ! "${w[0]}" =~ $mk_re ]] || w[0]="${BASH_REMATCH[1]}"
  while ((i < n)); do
    if [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
      i+=1
      continue
    fi
    name="${w[i]##*/}"
    case "$name" in
      sudo | doas | env | command | builtin | exec | nice | nohup | time | timeout | setsid | stdbuf | ionice | busybox | xargs)
        launcher="$name"
        i+=1
        ;;
      '{' | '!') i+=1 ;;
      --)
        i+=1
        launcher=""
        ;;
      -*)
        case "$launcher:$name" in
          sudo:-[ugChpRTUa] | sudo:--user | sudo:--group | sudo:--chdir | sudo:--host | sudo:--prompt | sudo:--chroot | sudo:--command-timeout | sudo:--other-user | sudo:--exec-dir | \
            doas:-u | \
            env:-[uCS] | env:--unset | env:--chdir | env:--split-string | \
            timeout:-[ks] | timeout:--kill-after | timeout:--signal | \
            nice:-n | nice:--adjustment | \
            stdbuf:-[ioe] | stdbuf:--input | stdbuf:--output | stdbuf:--error | \
            ionice:-[cn] | ionice:--class | ionice:--classdata | \
            xargs:-[aIdELnPs]) i+=2 ;;
          *) i+=1 ;;
        esac
        ;;
      [0-9]*)
        [[ -n "$launcher" ]] || break
        i+=1
        ;;
      *) break ;;
    esac
  done
  ((i < n)) || return 0
  case "$name" in
    rm)
      for ((k = i + 1; k < n; k++)); do
        [[ "${w[k]}" != -- ]] || break
        [[ ! "${w[k]}" =~ ^(-[A-Za-z]*[rR][A-Za-z]*|--recursive)$ ]] || recursive=1
      done
      ((recursive)) || return 0
      for ((k = i + 1; k < n; k++)); do
        [[ "${w[k]}" == -* ]] || rdt_text_operand "${w[k]}" "${q[k]:-0}"
      done
      ;;
    find)
      [[ " ${w[*]:i} " == *" -delete "* || " ${w[*]:i} " =~ \ -exec(dir)?\ (/bin/)?rm\ -[A-Za-z]*[rR] ]] || return 0
      [[ " ${w[*]:i} " != *" -"*name" "* && " ${w[*]:i} " != *" -"*path" "* && " ${w[*]:i} " != *" -"*regex" "* ]] || return 0
      k=$((i + 1))
      while ((k < n)); do
        case "${w[k]}" in
          -H | -L | -P | -O*) k=$((k + 1)) ;;
          -D) k=$((k + 2)) ;;
          *) break ;;
        esac
      done
      for (( ; k < n; k++)); do
        [[ "${w[k]}" != -* ]] || break
        rdt_text_operand "${w[k]}" "${q[k]:-0}"
      done
      ;;
    eval) rdt_text_scan "${w[*]:i+1}" "$rdt_tx_level" ;;
    bash | sh | zsh | dash | ksh | mksh | ash | yash | csh | tcsh | rbash | fish)
      local want_c=0
      for ((k = i + 1; k < n; k++)); do
        case "${w[k]}" in
          --)
            k=$((k + 1))
            break
            ;;
          -o | +o | -O | +O | --rcfile | --init-file) k=$((k + 1)) ;;
          --*) ;;
          -* | +*)
            [[ "${w[k]}" == -*c* ]] && want_c=1
            [[ "${w[k]}" == *[oO]* ]] && k=$((k + 1))
            ;;
          *) break ;;
        esac
      done
      ((want_c && k < n)) && rdt_text_scan "${w[k]}" "$rdt_tx_level"
      ;;
    *) ;;
  esac
  return 0
}

rdt_text_operand() {
  local t="$1" low="${1,,}" rest="$1"
  if [[ "$t" =~ ^$RDT_TX_HOME(/|$) ]]; then
    ((${rdt_tx_home:-1})) || return 0
    rest="${t#"${BASH_REMATCH[1]}"}"
  elif [[ "$t" != /* && ! "$t" =~ ^[A-Za-z]:[/\\] ]]; then
    return 0
  fi
  [[ "$rest" != *[\$\`$'\001']* ]] || return 0
  low="${low//\$home/\$HOME}"
  low="${low//\$\{home\}/\$\{HOME\}}"
  if [[ "$low" =~ $RDT_TX_TOP ]]; then rdt_block "root-operand" "$t"; fi
  if ((rdt_tx_level != 1)) || [[ "$t" == *..* ]]; then rdt_delete_operand "$t" "$2"; fi
}
