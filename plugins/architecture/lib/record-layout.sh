#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'record-layout.sh: source this file; it is not a command\n' >&2
  exit 2
fi

_RECORD_LAYOUT_AWK="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/record-layout.awk"

record_layout_problem() {
  local record="$1"
  shift
  awk -v layout="$*" -f "$_RECORD_LAYOUT_AWK" "$record"
}
