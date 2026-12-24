# shellcheck shell=bash
# shellcheck disable=SC2034  # false-positive: the sourcing stages read records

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
