#!/usr/bin/env bash
set -euo pipefail

against="against"
if [[ "${1:-}" == "--notice" ]]; then
  against="${2:?missing --notice argument}"
  shift 2
fi
if [[ "$#" -eq 0 ]]; then
  echo "::error::run-pr-diff-gate.sh requires a gate command" >&2
  exit 2
fi

if [[ "${GITHUB_EVENT_NAME:-}" != "pull_request" ]]; then
  echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-} event; there is no base ref to diff $against."
  exit 0
fi

base_ref="${BASE_REF:?BASE_REF is required}"
"$@" "origin/$base_ref"
