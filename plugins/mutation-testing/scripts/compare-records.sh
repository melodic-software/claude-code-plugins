#!/usr/bin/env bash
set -uo pipefail

if (($# != 2)); then
  printf 'usage: compare-records.sh <before> <after>\n' >&2
  exit 2
fi
for f in "$1" "$2"; do
  [[ -f "$f" && -r "$f" ]] || {
    printf 'compare-records.sh: cannot read %s\n' "$f" >&2
    exit 2
  }
done

awk -F'\t' -f "$(dirname "${BASH_SOURCE[0]}")/compare-records.awk" -- "$1" "$2"
