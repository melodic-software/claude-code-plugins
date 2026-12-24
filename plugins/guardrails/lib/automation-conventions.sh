# GENERATED from lib/automation-conventions.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=sh

_ac_valid_path() {
  case "$1" in
    "" | .* | *. | *..* | *[!A-Za-z0-9_.]*) return 1 ;;
    *) return 0 ;;
  esac
}

_ac_check_source() {
  case "$1" in
    -) return 0 ;;
    "") return 2 ;;
    *)
      [ ! -L "$1" ] && [ -f "$1" ] && [ -r "$1" ]
      ;;
  esac
}

_ac_find_query_file() {
  if [ -n "${AUTOMATION_CONVENTIONS_DIR:-}" ]; then
    _ac_query_file="$AUTOMATION_CONVENTIONS_DIR/automation-conventions-query.$1"
    [ -s "$_ac_query_file" ]
    return "$?"
  fi
  case "$0" in
    */*) _ac_self_dir="${0%/*}" ;;
    *) _ac_self_dir=. ;;
  esac
  for _ac_dir in \
    "$_ac_self_dir" \
    "$_ac_self_dir/../lib" \
    "$_ac_self_dir/../lefthook/lib" \
    "$_ac_self_dir/../../lefthook/lib"; do
    _ac_query_file="$_ac_dir/automation-conventions-query.$1"
    [ ! -s "$_ac_query_file" ] || return 0
  done
  return 1
}

_ac_run_jq() {
  if [ "$2" = "-" ]; then
    jq -rs --arg mode "$1" --arg key_path "$3" -f "$_ac_query_file" 2>/dev/null
  else
    jq -rs --arg mode "$1" --arg key_path "$3" -f "$_ac_query_file" -- "$2" 2>/dev/null
  fi
}

_ac_run_node() {
  node "$_ac_query_file" "$2" "$3" "$1" 2>/dev/null
}

_ac_print_lines() {
  _ac_cr="$(printf '\r')"
  case "$1" in
    "") ;;
    *"$_ac_cr"*)
      while IFS= read -r _ac_line; do
        printf '%s\n' "${_ac_line%"$_ac_cr"}"
      done <<EOF
$1
EOF
      ;;
    *) printf '%s\n' "$1" ;;
  esac
}

_ac_query() {
  [ "$#" -eq 3 ] || return 2
  _ac_valid_path "$3" || return 2
  _ac_check_source "$2" || return "$?"
  for _ac_reader in jq:jq node:mjs; do
    command -v "${_ac_reader%:*}" >/dev/null 2>&1 || continue
    _ac_find_query_file "${_ac_reader#*:}" || continue
    _ac_rc=0
    _ac_out="$("_ac_run_${_ac_reader%:*}" "$@")" || _ac_rc=$?
    case "$_ac_rc" in
      0)
        _ac_print_lines "$_ac_out"
        return 0
        ;;
      4) return 1 ;;
      2 | 5) return 2 ;;
      6) return 4 ;;
      7) return 5 ;;
      *) ;;
    esac
  done
  return 3
}

automation_conventions_get() {
  _ac_query get "$@"
}

automation_conventions_list() {
  _ac_query list "$@"
}

automation_conventions_get_line() {
  _ac_query line "$@"
}

automation_conventions_list_lines() {
  _ac_query lines "$@"
}

_ac_unread_cause() {
  _ac_cause='was not read, because neither jq nor node is on PATH'
  _ac_fix='install a working jq (https://jqlang.org/download/) or Node.js (https://nodejs.org/en/download)'
  for _ac_reader in jq:jq node:mjs; do
    command -v "${_ac_reader%:*}" >/dev/null 2>&1 || continue
    if _ac_find_query_file "${_ac_reader#*:}"; then
      _ac_cause="was not read, because the ${_ac_reader%:*} on PATH failed to run"
    else
      _ac_place='beside automation-conventions.sh'
      [ -z "${AUTOMATION_CONVENTIONS_DIR:-}" ] || _ac_place="in $AUTOMATION_CONVENTIONS_DIR"
      _ac_cause="was not read, because automation-conventions-query.${_ac_reader#*:} is missing or empty $_ac_place"
      _ac_fix='restore it from Git or run the sync that writes it; for an installed or fetched hook, repeat the install with --force (lefthook install --force for a folder in lefthook-remotes); for an installed plugin, uninstall that plugin and install it again'
    fi
    return 0
  done
}

automation_conventions_unread_reason() {
  _ac_fix='correct it in that file'
  case "$1" in
    3) _ac_unread_cause ;;
    4) _ac_cause="gives ${2:-this setting} a value that is empty, of the wrong type or has a control character" ;;
    5) _ac_cause="holds something other than an object where ${2:-this setting} belongs" ;;
    *)
      _ac_cause='does not parse'
      _ac_fix='correct its JSON'
      ;;
  esac
  printf '%s. Not a fix: deleting automation.json or its settings. Fix: %s' "$_ac_cause" "$_ac_fix"
}
