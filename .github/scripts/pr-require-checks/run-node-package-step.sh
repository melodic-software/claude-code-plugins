#!/usr/bin/env bash
set -euo pipefail

dir=""
if [[ "${1:-}" == "--dir" ]]; then
  dir="${2:?missing --dir argument}"
  shift 2
fi
pkg="${1:?missing package path}"
shift
if [[ "$#" -eq 0 ]]; then
  echo "::error::run-node-package-step.sh requires a command" >&2
  exit 2
fi

[[ " ${PACKAGES:-} " == *" $pkg "* ]] || exit 0
if [[ -n "$dir" ]]; then
  cd "$dir"
fi
"$@"
