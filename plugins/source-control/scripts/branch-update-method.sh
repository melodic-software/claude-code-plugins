#!/usr/bin/env bash
set -uo pipefail

PROGRAM="$(dirname "${BASH_SOURCE[0]}")/branch-update-method.jq"

command -v jq >/dev/null 2>&1 || {
  echo "branch-update-method.sh: jq not found on PATH" >&2
  exit 2
}

case "$*" in
  '') decision=$(jq -c -s --argjson list false -f "$PROGRAM") || exit 2 ;;
  --rows) decision=$(jq -r -n --argjson list true -f "$PROGRAM") || exit 2 ;;
  *)
    echo "usage: branch-update-method.sh [--rows] <signals.json" >&2
    exit 2
    ;;
esac
printf '%s\n' "$decision"
