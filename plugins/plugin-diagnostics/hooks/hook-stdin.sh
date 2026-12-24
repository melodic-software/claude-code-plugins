# GENERATED from lib/hook-stdin.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

[[ -n "${_HOOK_UTILS_LOADED:-}" || -n "${_HOOK_STDIN_LOADED:-}" ]] && return 0
readonly _HOOK_STDIN_LOADED=1

if ! declare -F hook::jq_fields >/dev/null 2>&1; then
  # shellcheck source=hook-json.sh
  source "${BASH_SOURCE[0]%/*}/hook-json.sh"
fi

# read -N needs bash 4.1:
# https://tiswww.case.edu/php/chet/bash/NEWS
hook::read_supports_nchars() {
  ((BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 1)))
}

readonly HOOK_STDIN_READ_TIMEOUT_MIN_MICROS=10

# A fractional read -t timeout needs bash 4.0:
# https://tiswww.case.edu/php/chet/bash/NEWS
hook::read_supports_fractional_timeout() {
  ((BASH_VERSINFO[0] >= 4))
}

hook::resolve_read_timeout_to() {
  local __hu_dest="$1"
  local __hu_t="${CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT:-2}"
  local __hu_micros=0
  if [[ "$__hu_t" != "2" ]]; then
    if ! hook::_micros_to __hu_micros "$__hu_t" || ((__hu_micros < HOOK_STDIN_READ_TIMEOUT_MIN_MICROS)) ||
      { [[ "$__hu_t" == *.* ]] && ! hook::read_supports_fractional_timeout; }; then
      __hu_t=2
    fi
  fi
  printf -v "$__hu_dest" '%s' "$__hu_t"
}

hook::_micros_to() {
  [[ "$2" =~ ^([0-9]+)(\.([0-9]+))?$ ]] || return 1
  local __hu_mi_frac="${BASH_REMATCH[3]:-}000000"
  printf -v "$1" '%s' "$((10#${BASH_REMATCH[1]} * 1000000 + 10#${__hu_mi_frac:0:6}))"
}

HOOK_STDIN_READ_SLICES=4

hook::resolve_read_slice_to() {
  local __hu_t="$1" __hu_slice="" __hu_micros __hu_milli
  local __hu_slice_dest="$2" __hu_count_dest="$3"
  if hook::_micros_to __hu_micros "$__hu_t" && ((HOOK_STDIN_READ_SLICES > 0)); then
    __hu_milli=$(((__hu_micros / HOOK_STDIN_READ_SLICES + 500) / 1000))
    printf -v __hu_slice '%d.%03d' "$((__hu_milli / 1000))" "$((__hu_milli % 1000))"
  fi
  if [[ "$__hu_slice" =~ ^[0-9]+\.[0-9]+$ ]] && ! [[ "$__hu_slice" =~ ^0+\.0+$ ]] &&
    hook::read_supports_fractional_timeout; then
    printf -v "$__hu_slice_dest" '%s' "$__hu_slice"
    printf -v "$__hu_count_dest" '%s' "$HOOK_STDIN_READ_SLICES"
    return 0
  fi
  printf -v "$__hu_slice_dest" '%s' "$__hu_t"
  printf -v "$__hu_count_dest" '%s' "1"
}

hook::buffer_stdin_to() {
  local __hu_dest="$1"
  shift
  local __hu_input="" __hu_chunk="" __hu_read_rc=0 __hu_stalled=0
  local __hu_idle_slices=0 __hu_validated=0
  local __hu_read_timeout __hu_read_slice __hu_slice_count
  hook::resolve_read_timeout_to __hu_read_timeout
  hook::resolve_read_slice_to "$__hu_read_timeout" __hu_read_slice __hu_slice_count
  local -a __hu_read_opts=(-r -t "$__hu_read_slice")
  if hook::read_supports_nchars; then
    __hu_read_opts+=(-N 65536)
  else
    __hu_read_opts+=(-d '')
  fi
  while :; do
    __hu_chunk=""
    __hu_read_rc=0
    # shellcheck disable=SC2162 # false-positive: -r is in __hu_read_opts; shellcheck cannot see through the array
    IFS= read "${__hu_read_opts[@]}" __hu_chunk || __hu_read_rc=$?
    __hu_input+="$__hu_chunk"
    [[ -n "$__hu_chunk" ]] && __hu_idle_slices=0
    if ((__hu_read_rc == 0)); then
      [[ -n "$__hu_chunk" ]] || break
      continue
    fi
    if ((__hu_read_rc > 128)); then
      if [[ -n "$__hu_chunk" ]]; then
        if hook::json_complete "${__hu_input//$'\r'/}"; then
          __hu_validated=1
          break
        fi
        continue
      fi
      if ((__hu_idle_slices == 0)) && hook::json_complete "${__hu_input//$'\r'/}"; then
        __hu_validated=1
        break
      fi
      ((__hu_idle_slices++))
      ((__hu_idle_slices >= __hu_slice_count)) || continue
      __hu_stalled=1
    fi
    break
  done
  __hu_input="${__hu_input//$'\r'/}"
  if [[ -z "$__hu_input" ]]; then
    ((__hu_stalled)) || return 1
    echo "BLOCKED: hook stdin timed out before a complete JSON payload arrived." >&2
    return 2
  fi
  local __hu_jq_rc=0
  if (($#)); then
    local __hu_fields_rc=0
    hook::jq_fields "$__hu_input" "$@" || __hu_fields_rc=$?
    if ((__hu_fields_rc == 2)); then
      __hu_jq_rc=2
    fi
  elif ((__hu_validated == 0)) && command -v jq >/dev/null 2>&1 &&
    ! hook::_json_object_proven "$__hu_input"; then
    printf '%s' "$__hu_input" | jq -e . >/dev/null 2>&1 || __hu_jq_rc=$?
  fi
  if ((__hu_jq_rc != 0 && __hu_jq_rc != 127)); then
    if ((__hu_stalled)); then
      echo "BLOCKED: hook stdin timed out before a complete JSON payload arrived." >&2
      return 2
    fi
    [[ -n "${__hu_input//[[:space:]]/}" ]] || return 1
    local __hu_jq_err=""
    __hu_jq_err=$(printf '%s' "$__hu_input" | jq -e . 2>&1 >/dev/null) || true
    if [[ "$__hu_jq_err" == *Unfinished* ]]; then
      echo "hook stdin was cut short: ${#__hu_input} characters of a JSON payload arrived, then the pipe closed before the document was complete (a transport fault, not a property of the tool call)." >&2
      return 3
    fi
    echo "BLOCKED: hook stdin is not valid JSON." >&2
    return 2
  fi
  printf -v "$__hu_dest" '%s' "$__hu_input"
}

hook::buffer_stdin() {
  local __hu_buf
  hook::buffer_stdin_to __hu_buf || return $?
  printf '%s' "$__hu_buf"
}
