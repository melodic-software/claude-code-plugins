# shellcheck shell=bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'json-escape.sh: source this file; it is not a command\n' >&2
  exit 2
fi

[[ -z "${_LIB_JSON_ESCAPE_LOADED:-}" ]] || return 0
_LIB_JSON_ESCAPE_LOADED=1

JSON_ESC=""

json_escape() {
  local s="$1" code oct hex ch
  local min_ctrl=1 max_ctrl=31
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/\\t}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\n'/\\n}"
  if [[ "$s" == *[[:cntrl:]]* ]]; then
    for ((code = min_ctrl; code <= max_ctrl; code++)); do
      case "$code" in
        9 | 10 | 13) continue ;;
        *) ;;
      esac
      printf -v oct '%03o' "$code"
      printf -v hex '%02x' "$code"
      printf -v ch '%b' "\\0$oct"
      s="${s//"$ch"/\\u00$hex}"
    done
  fi
  JSON_ESC="$s"
}

json_escaped() {
  json_escape "$1"
  printf '%s' "$JSON_ESC"
}

json_str() {
  json_escape "$1"
  printf '"%s"' "$JSON_ESC"
}
