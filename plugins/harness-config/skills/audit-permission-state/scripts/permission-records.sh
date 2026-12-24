# shellcheck shell=bash
# shellcheck disable=SC2034 # the sourcing stages read both names

PERMISSION_RECORDS_AWK="$(<"${BASH_SOURCE[0]%"${BASH_SOURCE[0]##*/}"}permission-records.awk")"

read_records() {
  local upstream="$1" purpose="$2"
  if [[ ! -t 0 ]]; then
    records="$(cat)"
    return 0
  fi
  if [[ ! -r "$upstream" ]]; then
    echo "ERROR: cannot read $upstream — nothing to $purpose" >&2
    exit 2
  fi
  records="$(bash "$upstream")" || exit $?
}
