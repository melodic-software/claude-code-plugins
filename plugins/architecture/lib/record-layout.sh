#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'record-layout.sh: source this file; it is not a command\n' >&2
  exit 2
fi

_RECORD_LAYOUT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RECORD_OPEN_ARRAY_AWK="$_RECORD_LAYOUT_DIR/open-array.awk"

record_layout_problem() {
  awk -f "$RECORD_OPEN_ARRAY_AWK" -f "$_RECORD_LAYOUT_DIR/record-layout.awk" "$1"
}
