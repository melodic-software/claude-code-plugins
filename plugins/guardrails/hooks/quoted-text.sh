# shellcheck shell=bash

[[ -n "${_GUARD_QUOTED_TEXT_LOADED:-}" ]] && return 0
_GUARD_QUOTED_TEXT_LOADED=1

_QT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_QT_DIR" == "${BASH_SOURCE[0]}" ]] && _QT_DIR=.
QT_JQ=""
IFS= read -r -d '' QT_JQ 2>/dev/null <"$_QT_DIR/quoted-text.jq" || :

QT_MAX_LEN=65536
QT_MAX_RAW=131072
QT_FOR=""
QT_READ=0
QT_VIEW=""
QT_SHELL=""
QT_CLASS=()
QT_TEXT=()
: "${HOOK_BPS_ZSH_FOR:=}" "${HOOK_BPS_ZSH_AS:=}" "${HOOK_BPS_ZSH_EDITS:=}" "${HOOK_BPS_TIMEOUT:=5}"

qt::_jq() {
  {
    {
      jq -r "$QT_JQ" <&0 2>/dev/null >&3 &
      printf '%s\n' "$!"
      wait "$!"
      printf '%s\n' "$?"
    } 2>/dev/null | {
      local p rc
      read -r p
      read -r -t "$HOOK_BPS_TIMEOUT" rc && exit "$rc"
      kill "$p" 2>/dev/null
      exit 142
    }
  } 3>&1
}

qt::read() {
  ((QT_READ)) && [[ "$1" == "$QT_FOR" || "$1" == "$QT_VIEW" ]] && return 0
  QT_READ=1
  QT_FOR="$1"
  QT_VIEW="$1"
  QT_SHELL="$1"
  QT_CLASS=()
  QT_TEXT=()
  local re=$'<<-?[ \t]*[^ \t\n;&|<>()]*[\'"\\\\]'
  [[ "$1" == *'<<'* && "$1" =~ $re ]] || return 0
  ((${#1} <= QT_MAX_RAW)) || return 0
  local -a HOOK_HEREDOC_BODIES=() rows=()
  hook::bash_parse_segments_shfmt "$1" : 1 || return 0
  ((${#HOOK_HEREDOC_BODIES[@]} <= 32)) || return 0
  local text="$1" out
  [[ "$1" != "$HOOK_BPS_ZSH_FOR" ]] || text="${HOOK_BPS_ZSH_AS:-$1}"
  out=$(
    set -o pipefail
    hook::_bps_json bash "$text" "$HOOK_BPS_TIMEOUT" | qt::_jq
  ) || return 0
  out="${out//$'\r'/}"
  [[ -n "$out" ]] || return 0
  mapfile -t rows <<<"$out"
  ((${#rows[@]} == ${#HOOK_HEREDOC_BODIES[@]})) || return 0
  [[ "${rows[*]}" == *' '[!s]* ]] || return 0
  hook::_c_locale qt::_cut "$1"
}

qt::_unmap_to() {
  local -i _qu_p=$2 _qu_sh=0 _qu_j _qu_s _qu_e _qu_n=${#_qt_es[@]}
  for ((_qu_j = _qu_n - 1; _qu_j >= 0; _qu_j--)); do
    _qu_s=$((_qt_es[_qu_j] + _qu_sh))
    ((_qu_p <= _qu_s)) && break
    _qu_e=${_qt_ee[_qu_j]}
    _qu_sh=$((_qu_sh + _qt_el[_qu_j] - (_qu_e - _qt_es[_qu_j])))
  done
  printf -v "$1" '%d' $((_qu_p - _qu_sh))
}

qt::_cut() {
  local t="$1" e s u c body end view="" shell="" at=0
  local -a _qt_es=() _qt_ee=() _qt_el=()
  if [[ "$t" == "$HOOK_BPS_ZSH_FOR" && -n "$HOOK_BPS_ZSH_EDITS" ]]; then
    local _qt_s _qt_e _qt_i
    while read -r _qt_s _qt_e _qt_i; do
      [[ -n "$_qt_s" && -n "$_qt_e" ]] || continue
      _qt_es+=("$_qt_s")
      _qt_ee+=("$_qt_e")
      _qt_el+=("${#_qt_i}")
    done <<<"$HOOK_BPS_ZSH_EDITS"
  fi
  local -i i
  for i in "${!rows[@]}"; do
    c="${rows[i]#* }"
    e="${HOOK_HEREDOC_BODIES[i]}"
    s="${e%% *}"
    e="${e#* }"
    u="${e%% *}"
    if ((${#_qt_es[@]})); then
      qt::_unmap_to s "$s"
      qt::_unmap_to u "$u"
    fi
    body=""
    if [[ "$c" != s && "$s" -ge "$at" ]]; then
      body="${t:s:u-s}"
      end="${body%$'\n'}"
      if [[ "$end" == *$'\n'* ]]; then body="${end%$'\n'*}"$'\n'; else body=""; fi
      view+="${t:at:s-at}"
      shell+="${t:at:s-at}"
      [[ "$c" == d ]] || view+="$body"
      at=$((s + ${#body}))
    else
      c=s
    fi
    QT_CLASS+=("$c")
    [[ "$c" != d ]] || body=""
    QT_TEXT+=("$body")
  done
  QT_VIEW="$view${t:at}"
  QT_SHELL="$shell${t:at}"
}

QT_NAMES_RE='\.git[\\/'"'"'"]|\.gitconfig|\.config[\\/]+git|\.githooks|\.husky|git-common-dir|git-path|hookspath|lefthook[_-](exclude|local)|exclude_tags|skip[[:space:]]*:|only[[:space:]]*:|(merge|enqueue)pullrequest|(enable|disable)pullrequestautomerge|update(pullrequest|issue)|labelids|(remove|delete|update|clear)label|remove-label|issues/[^[:space:]]*labels|labels/|label[[:space:]]+(delete|edit)|gh(\.exe)?([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+pr([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+merge|pulls/[^[:space:]/]+/(ccr/auto_)?merge|gh(\.exe)?([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+auth([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+token|git(\.exe)?[[:space:]][^;&|]*credential|git-credential-|printenv|jq[[:space:]][^;&|]*env|\$env|reg(\.exe)?[[:space:]]+query|\$\{?[a-z0-9_]*(token|secret|api_?key|private_?key|access_?key|password|passwd|credential|auth)[a-z0-9_]*\}?|(^|[^a-z0-9_])(\.env([^a-z0-9_]|$)|[._]netrc|\.git-credentials|\.credentials\.json|\.docker[\\/]+config\.json|\.ssh[\\/]+id_|\.aws[\\/]+credentials)'

qt::within_to() {
  local -i i
  local hp="" h="" top="" top_p="" hp_abs="" hp_p="" rel="" cwd="${RUN_GUARDS_FIELD['.cwd']:-$PWD}"
  local -a hps=()
  printf -v "$1" '%s' "$QT_VIEW"
  ((${#QT_TEXT[@]} > 0 && $2 > 0 && ${#QT_VIEW} > $2 && ${#QT_VIEW} <= QT_MAX_LEN)) || return 0
  [[ ! "${QT_SHELL,,}" =~ $QT_NAMES_RE ]] || return 0
  if [[ -d "$cwd" ]]; then
    hp=$(git -C "$cwd" config --get core.hooksPath 2>/dev/null || true)
    hp="${hp//$'\r'/}"
    hp="${hp#./}"
    hp="${hp%/}"
    if [[ -n "$hp" && "$hp" != /dev/null ]]; then
      hps+=("${hp,,}")
      top=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null || true)
      top="${top//$'\r'/}"
      top="${top%/}"
      hp_abs="${hp//\\//}"
      [[ "$hp_abs" == \~/* ]] && hp_abs="$HOME/${hp_abs#\~/}"
      [[ "$hp_abs" == /* || -z "$top" ]] || hp_abs="$top/$hp_abs"
      hp_abs="${hp_abs%/}"
      [[ -n "$hp_abs" && "${hp_abs,,}" != "${hp,,}" ]] && hps+=("${hp_abs,,}")
      if [[ -n "$top" && "$hp_abs" == "$top"/* ]]; then
        rel="${hp_abs#"$top"/}"
        [[ -n "$rel" ]] && hps+=("${rel,,}")
      fi
      if [[ -n "$top" && -d "$top" ]]; then
        top_p=$(CDPATH='' cd -P -- "$top" 2>/dev/null && pwd -P) || top_p=""
        top_p="${top_p%/}"
      fi
      if [[ -n "$hp_abs" && -d "$hp_abs" ]]; then
        hp_p=$(CDPATH='' cd -P -- "$hp_abs" 2>/dev/null && pwd -P) || hp_p=""
        hp_p="${hp_p%/}"
        [[ -n "$hp_p" ]] && hps+=("${hp_p,,}")
        if [[ -n "$top_p" && "$hp_p" == "$top_p"/* ]]; then
          rel="${hp_p#"$top_p"/}"
          [[ -n "$rel" ]] && hps+=("${rel,,}")
        fi
      else
        [[ "$hp_abs" == *..* ]] && return 0
        if [[ -n "$top_p" && "$hp_abs" == "$top_p"/* ]]; then
          rel="${hp_abs#"$top_p"/}"
          [[ -n "$rel" ]] && hps+=("${rel,,}")
        fi
      fi
    fi
  fi
  for h in ${hps[@]+"${hps[@]}"}; do
    [[ "${QT_SHELL,,}" != *"$h"* ]] || return 0
  done
  for i in "${!QT_TEXT[@]}"; do
    case "${QT_CLASS[i]:-}" in
      d | t0 | py | js | pyf | jsf) ;;
      *) return 0 ;;
    esac
    [[ ! "${QT_TEXT[i],,}" =~ $QT_NAMES_RE ]] || return 0
    for h in ${hps[@]+"${hps[@]}"}; do
      [[ "${QT_TEXT[i],,}" != *"$h"* ]] || return 0
    done
  done
  printf -v "$1" '%s' "$QT_SHELL"
}
